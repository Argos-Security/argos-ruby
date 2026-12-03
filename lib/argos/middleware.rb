require "rack"
require "stringio"

module Argos
  class Middleware
    def initialize(app, client:, mode: :async, check_blocklist: true, exclude_paths: ["/health", "/metrics", "/_health", "/favicon.ico"], include_body: true, include_headers: true, identity_header: "X-User-ID")
      @app = app
      @client = client
      @mode = mode
      @check_blocklist = check_blocklist
      @exclude_paths = exclude_paths
      @include_body = include_body
      @include_headers = include_headers
      @identity_header = identity_header
      @payload_builder = Utils::PayloadBuilder.new(
        include_body: include_body,
        include_headers: include_headers,
        identity_header: identity_header
      )
    end

    def call(env)
      request = Rack::Request.new(env)
      
      # Skip excluded paths
      if @exclude_paths.any? { |path| request.path.start_with?(path) }
        return @app.call(env)
      end

      client_ip = extract_ip(request)
      user_id = extract_user_id(request)

      if @check_blocklist
        status = @client.check_access(ip: client_ip, user_id: user_id)
        if status[:blocked]
          reason = status[:block_reason] || "blocked by Argos"
          return blocked_response(reason)
        end
      end

      # Extract request details
      method = request.request_method
      path = request.fullpath # includes query string
      query_hash = request.GET || {}
      user_agent = request.user_agent || ""
      
      headers = extract_headers(env)
      
      body_str = ""
      if @include_body
        body_io = request.body
        if body_io
          begin
            body_io.rewind if body_io.respond_to?(:rewind)
            body_str = body_io.read || ""
            # Replace rack.input with a fresh StringIO so the downstream app
            # can read the body again (Rack::Lint input is not rewindable).
            env["rack.input"] = StringIO.new(body_str)
            env["rack.input"].rewind
          rescue StandardError
            # Ignore non-rewindable stream errors — body capture is best-effort
          end
        end
      end

      packet = @payload_builder.build_packet(
        method: method,
        path: path,
        query: query_hash,
        user_id: user_id,
        client_ip: client_ip,
        user_agent: user_agent,
        source: "middleware-rack-#{@mode}",
        environment_id: @client.environment_id,
        body: body_str,
        headers: headers
      )

      if @mode == :sync
        begin
          event = @client.ingest(packet[:payload], packet[:metadata])

          if @client.is_blocked_verdict?(event)
            reason = event.dig("decision", "reason") ||
                     event["reason"] ||
                     "Request blocked by Argos security policy"
            return blocked_response(reason)
          end

          env["argos_event"]   = event
          env["argos_verdict"] = @client.normalize_verdict(event)
        rescue StandardError
          # Fail open — never bring the host app down because of Argos
        end
      else
        @client.queue_event(packet[:payload], packet[:metadata])
      end

      status, headers, body = @app.call(env)

      if (verdict = env["argos_verdict"]) && !verdict.empty?
        headers = headers.dup
        headers["x-argos-verdict"] = verdict
        reason = env.dig("argos_event", "decision", "reason") || env.dig("argos_event", "reason")
        headers["x-argos-reason"] = reason if reason
      elsif @mode == :async
        headers = headers.dup
        headers["x-argos-verdict"] = "allow"
        headers["x-argos-reason"]  = "async_pending"
      end

      [status, headers, body]
    end

    private

    def extract_ip(request)
      # Rack has a good default ip extraction considering X-Forwarded-For
      request.ip || "127.0.0.1"
    end

    def extract_user_id(request)
      # Fallback checks
      env = request.env
      env["HTTP_#{@identity_header.upcase.tr('-', '_')}"] ||
      env["HTTP_X_USER_ID"] ||
      env["HTTP_X_AUTH_USER_ID"] ||
      "anonymous"
    end

    def extract_headers(env)
      headers = {}
      env.each do |k, v|
        if k.start_with?("HTTP_")
          # Convert HTTP_USER_AGENT -> User-Agent
          header_name = k[5..-1].split('_').map(&:capitalize).join('-')
          headers[header_name] = v
        elsif %w[CONTENT_TYPE CONTENT_LENGTH].include?(k)
          header_name = k.split('_').map(&:capitalize).join('-')
          headers[header_name] = v
        end
      end
      headers
    end

    def blocked_response(reason)
      body = { error: "blocked", reason: reason }.to_json
      [
        403,
        {
          "content-type" => "application/json",
          "x-argos-verdict" => "BLOCK",
          "x-argos-reason" => reason
        },
        [body]
      ]
    end
  end
end
