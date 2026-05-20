module Argos
  module Application
    module UseCases
      class HealthCheck
        def initialize(transport:)
          @transport = transport
        end

        def execute
          res = @transport.send(Ports::Outbound::TransportRequest.new(
            method: :get, endpoint: "/health",
          ))
          res.success?
        rescue
          false
        end
      end
    end
  end
end
