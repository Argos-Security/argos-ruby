require "json"

module Argos
  module Domain
    module Validation
      # Pure validator: given a parsed [[OpenApiSpec]] and a request
      # (method/path/body), returns a result hash. No I/O, no caching.
      module OpenApiValidator
        def self.validate(spec, method:, path:, headers: {}, query: {}, body: nil)
          normalized_method = method.to_s.downcase

          matched = spec.paths.find { |p| p[:regex].match?(path) }
          unless matched
            return {
              "valid"         => false,
              "route_matched" => false,
              "violations"    => [{
                "type"     => "UNKNOWN_ROUTE",
                "message"  => "No route matched in spec",
                "severity" => 80,
              }],
            }
          end

          operation = matched[:operations][normalized_method]
          unless operation
            return {
              "valid"         => false,
              "route_matched" => true,
              "matched_path"  => matched[:template],
              "violations"    => [{
                "type"     => "UNKNOWN_ROUTE",
                "message"  => "Method #{method.to_s.upcase} not allowed for #{matched[:template]}",
                "severity" => 80,
              }],
            }
          end

          violations   = []
          request_body = operation["requestBody"]
          has_json_body = request_body.is_a?(Hash) &&
                          request_body["content"].is_a?(Hash) &&
                          request_body["content"]["application/json"]

          if has_json_body && body && !body.to_s.empty?
            begin
              JSON.parse(body)
            rescue JSON::ParserError => e
              violations << {
                "type"     => "INVALID_BODY",
                "message"  => "Body is not valid JSON: #{e.message}",
                "severity" => 50,
              }
            end
          end

          {
            "valid"         => violations.empty?,
            "route_matched" => true,
            "matched_path"  => matched[:template],
            "violations"    => violations,
          }
        end
      end
    end
  end
end
