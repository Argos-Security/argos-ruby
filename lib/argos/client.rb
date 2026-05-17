require "net/http"
require "uri"
require "json"

module Argos
  class Client
    attr_reader :config, :spec_validator

    def initialize(config)
      @config = config
      @circuit_breaker = Core::CircuitBreaker.new(@config.circuit_breaker_threshold, @config.circuit_breaker_timeout)
      @retry = Core::RetryCalculator.new(
        base_delay: 0.5,
        max_delay: 30.0,
        multiplier: 2.0
      )
      @blocklist_cache = Core::BlocklistCache.new(ttl: @config.blocklist_cache_ttl)
      @queue = Core::EventQueue.new(self, max_size: @config.queue_size, flush_interval: @config.flush_interval)
      @spec_validator = Validation::SpecValidator.new(@config.base_url, @config.api_key)
      @environment_id_mutex = Mutex.new

      initialize_async
      @spec_validator.initialize_async
    end

    def environment_id
      @environment_id_mutex.synchronize { @config.environment_id }
    end

    def ingest(payload, metadata = nil)
      raise CircuitOpenError, "Circuit is open" if @circuit_breaker.open?

      meta = normalize_metadata(payload, metadata)
      validate_spec_locally(payload, meta)

      body = {
        payload: payload,
        metadata: meta
      }

      response = raw_request(:post, "/api/v1/ingest", body)
      
      event = parse_event(response)
      event["payload"] = payload

      if @config.auto_block_on_block && is_blocked_verdict?(event)
        client_ip = meta["client_ip"]
        env_id    = meta["env_id"] || environment_id

        if client_ip
          # Immediately update the local cache so subsequent requests are
          # blocked without waiting for the remote call to finish.
          @blocklist_cache.set("ip:#{client_ip}", true, "Auto-blocked: BLOCK verdict")

          Thread.new do
            begin
              # If env_id wasn't resolved yet (initialize_async still running),
              # wait up to 5 s and retry — mirrors Rust/Go behaviour.
              resolved_env_id = env_id
              if resolved_env_id.nil?
                5.times do
                  sleep 1
                  resolved_env_id = environment_id
                  break if resolved_env_id
                end
              end

              block_ip(client_ip, resolved_env_id, "Auto-blocked: BLOCK verdict") if resolved_env_id
            rescue => e
              # Swallow — never crash the host app
            end
          end
        end
      end

      event
    end

    def ingest_batch(payloads, metadatas = nil)
      raise CircuitOpenError, "Circuit is open" if @circuit_breaker.open?

      events = payloads.each_with_index.map do |p, i|
        m = metadatas && metadatas[i] ? metadatas[i] : nil
        { payload: p, metadata: normalize_metadata(p, m) }
      end

      response = raw_request(:post, "/api/v1/ingest/batch", { events: events })
      
      # Batch response mapping
      result = []
      if response["event_ids"].is_a?(Array)
        response["event_ids"].each_with_index do |id, i|
          result << { "id" => id, "signal" => "ACCEPTED", "payload" => payloads[i] }
        end
      end
      result
    end

    def queue_event(payload, metadata = nil)
      @queue.enqueue(payload, metadata)
    end

    def is_blocked?(ip)
      key = "ip:#{ip}"
      cached = @blocklist_cache.get(key)
      return cached if cached

      return [false, nil] if @circuit_breaker.open?

      begin
        response = raw_request(:get, "/api/v1/admin/blocklist/ip/check?ip=#{URI.encode_www_form_component(ip)}")
        blocked = response["blocked"] || false
        reason = response["reason"]
        @blocklist_cache.set(key, blocked, reason)
        [blocked, reason]
      rescue
        [false, nil]
      end
    end

    def is_user_blocked?(user_id)
      key = "user:#{user_id}"
      cached = @blocklist_cache.get(key)
      return cached if cached

      return [false, nil] if @circuit_breaker.open?

      begin
        response = raw_request(:get, "/api/v1/admin/blocklist/user/check?user_id=#{URI.encode_www_form_component(user_id)}")
        blocked = response["blocked"] || false
        reason = response["reason"]
        @blocklist_cache.set(key, blocked, reason)
        [blocked, reason]
      rescue
        [false, nil]
      end
    end

    def check_access(ip: nil, user_id: nil)
      status = {
        blocked: false,
        block_reason: nil,
        ip_blocked: false,
        ip_reason: nil,
        user_blocked: false,
        user_reason: nil
      }

      if ip
        blocked, reason = is_blocked?(ip)
        if blocked
          status[:ip_blocked] = true
          status[:ip_reason] = reason
          status[:blocked] = true
          status[:block_reason] = reason
        end
      end

      if user_id
        blocked, reason = is_user_blocked?(user_id)
        if blocked
          status[:user_blocked] = true
          status[:user_reason] = reason
          status[:blocked] = true
          status[:block_reason] = status[:block_reason] ? "#{status[:block_reason]}; #{reason}" : reason
        end
      end

      status
    end

    def block_ip(ip, env_id, reason = nil)
      body = { type: "ip", value: ip, environment_id: env_id, reason: reason || "blocked by Argos SDK" }
      raw_request(:post, "/api/v1/admin/blocklist", body)
    end

    def block_user(user_id, env_id, reason = nil)
      body = { type: "user", value: user_id, environment_id: env_id, reason: reason || "blocked by Argos SDK" }
      raw_request(:post, "/api/v1/admin/blocklist", body)
    end

    def unblock(entry_id)
      raw_request(:delete, "/api/v1/admin/blocklist/#{URI.encode_www_form_component(entry_id)}")
      true
    end

    def list_blocklist
      raw_request(:get, "/api/v1/admin/blocklist")
    rescue
      []
    end

    def get_decision(event_id)
      raw_request(:get, "/api/v1/events/#{URI.encode_www_form_component(event_id)}/decision")
    end

    def health_check
      raw_request(:get, "/health")
      true
    rescue
      false
    end

    # ---------------------------------------------------------------------------
    # Verdict helpers (public so middleware and other layers can use them)
    # ---------------------------------------------------------------------------

    # Normalises the verdict from an API response hash to an uppercase string.
    # Checks: signal → verdict → Verdict → decision.verdict  (same order as
    # Python's normalize_event_response and C#'s GetVerdict).
    def normalize_verdict(event)
      return "" unless event.is_a?(Hash)

      raw = event["signal"] ||
            event["verdict"] ||
            event["Verdict"] ||
            (event["decision"].is_a?(Hash) ? event["decision"]["verdict"] : nil)

      raw.to_s.upcase
    end

    # Returns true when the event carries a BLOCK verdict.
    def is_blocked_verdict?(event)
      normalize_verdict(event) == "BLOCK"
    end

    private

    def initialize_async
      Thread.new do
        begin
          if environment_id.nil?
            response = startup_request(:get, "/api/v1/me")
            if response && response["environment_id"]
              @environment_id_mutex.synchronize do
                @config.environment_id = response["environment_id"]
              end
            end
          end
        rescue => e
          # Ignore initialization errors in background
        end
      end
    end

    def startup_request(method, endpoint)
      uri = URI.parse("#{@config.base_url.chomp('/')}#{endpoint}")
      http = Net::HTTP.new(uri.host, uri.port)
      http.use_ssl = (uri.scheme == "https")
      http.open_timeout = 3.0
      http.read_timeout = 3.0
      req = Net::HTTP::Get.new(uri)
      req["X-API-Key"] = @config.api_key
      req["User-Agent"] = "Argos-Ruby-SDK/1.0.0"
      res = http.request(req)
      res.is_a?(Net::HTTPSuccess) ? JSON.parse(res.body.to_s) : nil
    rescue Exception
      nil
    end

    def normalize_metadata(payload, metadata)
      m = (metadata || {}).dup

      env_id = environment_id
      m["env_id"] = env_id if !m.key?("env_id") && env_id

      unless m.key?("client_ip")
        if m["ipAddress"]
          m["client_ip"] = m["ipAddress"]
        elsif payload["ip_address"]
          m["client_ip"] = payload["ip_address"]
        elsif payload["actor"] && payload["actor"]["ip"]
          m["client_ip"] = payload["actor"]["ip"]
        end
      end

      if !m.key?("externalID") && !m.key?("external_id")
        user_id = "anonymous"
        if payload["user_id"]
          user_id = payload["user_id"]
        elsif payload["actor"] && payload["actor"]["user_id"]
          user_id = payload["actor"]["user_id"]
        end
        m["externalID"] = user_id
      end

      m
    end

    def validate_spec_locally(payload, meta)
      return unless @spec_validator

      event = payload.is_a?(Hash) ? payload["event"] : nil
      method = event && event["method"]
      path   = event && event["path"]
      return unless method && path

      data = payload.is_a?(Hash) ? payload["data"] : nil
      headers = (data && data["headers"]) || {}
      query   = (data && data["query"])   || {}
      body    = data && data["body"]

      result = @spec_validator.validate(
        method:  method,
        path:    path,
        headers: headers,
        query:   query,
        body:    body
      )
      meta["sdk_validation"] = result.to_json if result
    rescue => e
      warn "[Argos-SDK] Event local validation error: #{e.message}"
    end

    KNOWN_EVENT_KEYS = %w[id event_id eventId eventID signal verdict Verdict].freeze
    private_constant :KNOWN_EVENT_KEYS

    def parse_event(response)
      return {} unless response.is_a?(Hash)
      response
    end

    def raw_request(method, endpoint, body = nil)
      uri = URI.parse("#{@config.base_url.chomp('/')}#{endpoint}")
      
      last_error = nil

      (0..@config.max_retries).each do |attempt|
        http = Net::HTTP.new(uri.host, uri.port)
        http.use_ssl = (uri.scheme == "https")
        http.open_timeout = @config.timeout
        http.read_timeout = @config.timeout

        request_class = case method
                        when :get then Net::HTTP::Get
                        when :post then Net::HTTP::Post
                        when :delete then Net::HTTP::Delete
                        else raise "Unsupported HTTP method"
                        end

        req = request_class.new(uri)
        req["X-API-Key"] = @config.api_key
        req["User-Agent"] = "Argos-Ruby-SDK/1.0.0"
        req["X-Argos-Schema-Version"] = "2"
        
        env_id = environment_id
        req["X-Environment-ID"] = env_id if env_id

        if body
          req.body = body.to_json
          req["Content-Type"] = "application/json"
        end

        begin
          res = http.request(req)
          res_body = res.body

          if res.is_a?(Net::HTTPSuccess)
            @circuit_breaker.record_success
            return res_body.to_s.empty? ? {} : JSON.parse(res_body)
          end

          if res.code.to_i == 401
            raise AuthenticationError.new("Invalid API key", 401, res_body)
          end

          if res.code.to_i == 403
            # If it's ingest, 403 is a BLOCK verdict
            if endpoint.include?("/ingest")
              begin
                parsed = JSON.parse(res_body)
                parsed["signal"] ||= "BLOCK"
                return parsed
              rescue JSON::ParserError
                return { "signal" => "BLOCK", "decision" => { "verdict" => "BLOCK", "reason" => "Access denied" } }
              end
            else
              raise AuthenticationError.new("Access denied", 403, res_body)
            end
          end

          if res.code.to_i == 429
            retry_after = res["Retry-After"] ? res["Retry-After"].to_f : 60.0
            raise RateLimitError.new("Rate limit exceeded", 429, res_body, retry_after)
          end

          if res.code.to_i >= 500
            raise ServerError.new("Server error: #{res.code}", res.code.to_i, res_body)
          end

          raise HttpError.new("API error: #{res.code}", res.code.to_i, res_body)

        rescue AuthenticationError, RateLimitError => e
          raise e
        rescue Net::OpenTimeout, Net::ReadTimeout => e
          last_error = TimeoutError.new(e.message)
        rescue StandardError => e
          last_error = e
        end

        if attempt < @config.max_retries
          delay = @retry.calculate_delay(attempt + 1)
          sleep(delay)
        else
          @circuit_breaker.record_failure
        end
      end

      raise last_error || Error.new("Unknown error occurred")
    end
  end
end
