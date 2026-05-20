require "net/http"
require "uri"
require "json"

module Argos
  module Adapters
    module Http
      # Default outbound transport — wraps `Net::HTTP`, applies SDK
      # headers, runs the retry loop, feeds success/failure into the breaker.
      class NetHttpTransport < Ports::Outbound::Transport
        def initialize(config:, breaker:, env_id_provider:)
          @config  = config
          @breaker = breaker
          @env_id  = env_id_provider
          @retry   = Domain::Resilience::RetryCalculator.new(
            base_delay: 0.5,
            max_delay:  30.0,
            multiplier: 2.0,
          )
        end

        def send(request)
          raise CircuitOpenError, "Circuit is open" if @breaker.open?

          url   = build_url(request)
          uri   = URI.parse(url)
          last_error = nil

          (0..@config.max_retries).each do |attempt|
            http = Net::HTTP.new(uri.host, uri.port)
            http.use_ssl = (uri.scheme == "https")
            http.open_timeout = @config.timeout
            http.read_timeout = @config.timeout

            req_class = case request.method
                        when :get    then Net::HTTP::Get
                        when :post   then Net::HTTP::Post
                        when :put    then Net::HTTP::Put
                        when :delete then Net::HTTP::Delete
                        else raise "Unsupported HTTP method: #{request.method}"
                        end
            req = req_class.new(uri.request_uri)

            apply_headers(req, request.extra_headers)
            if request.body
              req.body = request.body.to_json
              req["Content-Type"] = "application/json"
            end

            begin
              res     = http.request(req)
              status  = res.code.to_i
              body    = res.body.to_s
              if status >= 200 && status < 300
                @breaker.record_success
                return Ports::Outbound::TransportResponse.new(status: status, body: body)
              end
              # 5xx feeds breaker + retry; 4xx flows through.
              if status >= 500 && attempt < @config.max_retries
                sleep @retry.calculate_delay(attempt + 1)
                next
              end
              @breaker.record_failure if status >= 500
              retry_after = status == 429 && res["Retry-After"] ? res["Retry-After"].to_f : nil
              return Ports::Outbound::TransportResponse.new(
                status: status, body: body, retry_after_secs: retry_after,
              )
            rescue Net::OpenTimeout, Net::ReadTimeout => e
              last_error = TimeoutError.new(e.message)
            rescue StandardError => e
              last_error = e
            end

            if attempt < @config.max_retries
              sleep @retry.calculate_delay(attempt + 1)
            else
              @breaker.record_failure
            end
          end

          raise last_error || Error.new("Unknown transport error")
        end

        private

        def build_url(req)
          url = "#{@config.base_url.chomp('/')}#{req.endpoint}"
          if req.query && !req.query.empty?
            url += "?" + URI.encode_www_form(req.query)
          end
          url
        end

        def apply_headers(req, extra)
          req["X-API-Key"]              = @config.api_key
          req["User-Agent"]             = "Argos-Ruby-SDK/1.0.0"
          req["X-Argos-Schema-Version"] = "2"
          if (env_id = @env_id.call)
            req["X-Environment-ID"] = env_id
          end
          (extra || {}).each { |k, v| req[k] = v }
        end
      end
    end
  end
end
