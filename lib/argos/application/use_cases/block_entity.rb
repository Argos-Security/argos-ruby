module Argos
  module Application
    module UseCases
      class BlockEntity
        def initialize(transport:)
          @transport = transport
        end

        def block_ip(ip, env_id, reason = nil)
          body = { type: "ip", value: ip, environment_id: env_id, reason: reason || "blocked by Argos SDK" }
          Services::ResponseInterpreter.interpret(@transport.send(Ports::Outbound::TransportRequest.new(
            method: :post, endpoint: "/api/v1/admin/blocklist", body: body,
          )))
        end

        def block_user(user_id, env_id, reason = nil)
          body = { type: "user", value: user_id, environment_id: env_id, reason: reason || "blocked by Argos SDK" }
          Services::ResponseInterpreter.interpret(@transport.send(Ports::Outbound::TransportRequest.new(
            method: :post, endpoint: "/api/v1/admin/blocklist", body: body,
          )))
        end

        def unblock(entry_id)
          @transport.send(Ports::Outbound::TransportRequest.new(
            method: :delete, endpoint: "/api/v1/admin/blocklist/#{URI.encode_www_form_component(entry_id)}",
          ))
          true
        end

        def list
          Services::ResponseInterpreter.interpret(@transport.send(Ports::Outbound::TransportRequest.new(
            method: :get, endpoint: "/api/v1/admin/blocklist",
          )))
        rescue
          []
        end
      end
    end
  end
end
