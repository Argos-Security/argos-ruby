module Argos
  module Application
    module UseCases
      # Best-effort env_id detection via GET /api/v1/me. Mirrors the
      # Go reference SDK behaviour — fire-and-forget at construction.
      class DetectEnvironment
        def initialize(transport:, set_env:, get_env:, diagnostics:)
          @transport = transport
          @set_env   = set_env
          @get_env   = get_env
          @diag      = diagnostics
        end

        def execute
          return if @get_env.call
          res = @transport.send(Ports::Outbound::TransportRequest.new(
            method: :get, endpoint: "/api/v1/me",
          ))
          return unless res.success?
          data = Services::ResponseInterpreter.interpret(res)
          if data.is_a?(Hash) && data["environment_id"]
            @set_env.call(data["environment_id"])
            @diag.info("Auto-detected environment_id: #{data['environment_id']}")
          end
        rescue => e
          @diag.warn("Could not auto-detect environment_id: #{e.message}")
        end
      end
    end
  end
end
