module Argos
  module Application
    module UseCases
      class IngestBatch
        def initialize(transport:, env_id_provider:)
          @transport = transport
          @env_id    = env_id_provider
        end

        def execute(payloads, metadatas = nil)
          events = payloads.each_with_index.map do |p, i|
            m = metadatas && metadatas[i] ? metadatas[i] : nil
            meta = Domain::Events::EventNormalizer.normalize(p, m, @env_id.call)
            {
              payload:  Domain::Events::EventNormalizer.normalize_payload(p, meta),
              metadata: meta,
            }
          end

          res  = @transport.send(Ports::Outbound::TransportRequest.new(
            method: :post,
            endpoint: "/api/v1/ingest/batch",
            body: { events: events },
          ))
          data = Services::ResponseInterpreter.interpret(res)

          result = []
          if data.is_a?(Hash) && data["event_ids"].is_a?(Array)
            data["event_ids"].each_with_index do |id, i|
              result << { "id" => id, "signal" => "ACCEPTED", "payload" => payloads[i] }
            end
          end
          result
        end
      end
    end
  end
end
