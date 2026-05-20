module Argos
  module Application
    module UseCases
      class GetDecision
        def initialize(transport:)
          @transport = transport
        end

        def execute(event_id)
          Services::ResponseInterpreter.interpret(@transport.send(Ports::Outbound::TransportRequest.new(
            method: :get,
            endpoint: "/api/v1/events/#{URI.encode_www_form_component(event_id)}/decision",
          )))
        end
      end
    end
  end
end
