require "json"

module Argos
  module Application
    module Services
      # Translates raw transport responses into typed results or raises
      # the right Argos::Error subtype.
      module ResponseInterpreter
        # 403 on /ingest is the ML BLOCK verdict — surface its body to the
        # caller so it can be normalised into an event.
        def self.interpret_ingest(res)
          return parse(res.body) if res.success? || res.status == 403
          raise map_error(res)
        end

        def self.interpret(res)
          return parse(res.body) if res.success?
          raise map_error(res)
        end

        def self.parse(body)
          return {} if body.nil? || body.to_s.empty?
          JSON.parse(body)
        rescue JSON::ParserError
          {}
        end

        def self.map_error(res)
          case res.status
          when 401 then AuthenticationError.new("Invalid API key", 401, res.body)
          when 403 then AuthenticationError.new("Access denied",   403, res.body)
          when 429 then RateLimitError.new("Rate limit exceeded", 429, res.body, res.retry_after_secs || 60.0)
          else
            if res.status >= 500
              ServerError.new("Server error: #{res.status}", res.status, res.body)
            else
              HttpError.new("API error: #{res.status}", res.status, res.body)
            end
          end
        end
      end
    end
  end
end
