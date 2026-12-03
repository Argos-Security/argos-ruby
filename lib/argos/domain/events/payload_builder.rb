require "json"
require "time"

module Argos
  module Domain
    module Events
      # Constructs the `{payload, metadata}` packet shipped by every
      # framework middleware to `/api/v1/ingest`. Pure — no I/O.
      class PayloadBuilder
        def initialize(include_body: true, include_headers: true, identity_header: "X-User-ID")
          @include_body    = include_body
          @include_headers = include_headers
          @identity_header = identity_header
        end

        def build_packet(method:, path:, query:, user_id:, client_ip:, user_agent:,
                         source:, environment_id: nil, body: nil, headers: {})
          is_ajax = headers["X-Requested-With"] == "XMLHttpRequest" ||
                    headers.fetch("Accept", "").include?("application/json")
          content_length = headers.fetch("Content-Length", 0).to_i

          event = {
            "type"      => "http_request",
            "method"    => method.to_s.upcase,
            "path"      => path,
            "timestamp" => Time.now.utc.iso8601,
          }

          actor = {
            "user_id" => user_id || "anonymous",
            "ip"      => client_ip,
            "ua"      => user_agent,
          }

          data = {
            "headers"        => @include_headers ? headers : {},
            "query"          => query || {},
            "content_length" => content_length,
            "is_ajax"        => is_ajax,
          }

          if body && @include_body && !body.empty?
            data["body"] = body
            content_type = headers.fetch("Content-Type", "")
            if content_type.include?("application/json")
              begin
                data["json"] = JSON.parse(body)
              rescue JSON::ParserError
              end
            end
          end

          payload  = { "schema_version" => 2, "event" => event, "actor" => actor, "data" => data }
          metadata = {
            "source"         => source,
            "client_ip"      => client_ip,
            "schema_version" => "2",
            "userAgent"      => user_agent,
          }
          metadata["env_id"] = environment_id if environment_id

          { payload: payload, metadata: metadata }
        end
      end
    end
  end
end
