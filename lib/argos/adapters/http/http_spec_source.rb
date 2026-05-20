require "json"

module Argos
  module Adapters
    module Http
      # Default `SpecSource` — fetches OpenAPI from `GET /api/v1/spec`
      # via the shared transport.
      class HttpSpecSource < Ports::Outbound::SpecSource
        def initialize(transport:)
          @transport = transport
        end

        def fetch
          res = @transport.send(Ports::Outbound::TransportRequest.new(
            method: :get, endpoint: "/api/v1/spec",
          ))
          return nil unless res.success?

          envelope = JSON.parse(res.body) rescue nil
          return nil unless envelope.is_a?(Hash)
          raw = envelope["spec"]
          return nil if raw.nil? || raw.to_s.empty?
          raw.is_a?(String) ? raw : raw.to_json
        rescue
          nil
        end
      end
    end
  end
end
