module Argos
  module Application
    module UseCases
      # Single responsibility: ingest one event. Composes normalize →
      # validate → spec → transport → optional auto-block.
      class IngestEvent
        def initialize(config:, transport:, spec:, cache:, breaker:, block:, diagnostics:, env_id_provider:)
          @config    = config
          @transport = transport
          @spec      = spec
          @cache     = cache
          @breaker   = breaker
          @block     = block
          @diag      = diagnostics
          @env_id    = env_id_provider
        end

        def execute(payload, metadata = nil)
          raise CircuitOpenError, "Circuit is open" if @breaker.open?

          meta = Domain::Events::EventNormalizer.normalize(payload, metadata, @env_id.call)
          Domain::Validation::MetadataValidator.validate!(meta)
          normalized = Domain::Events::EventNormalizer.normalize_payload(payload, meta)
          attach_spec_validation(normalized, meta)

          res = @transport.send(Ports::Outbound::TransportRequest.new(
            method: :post,
            endpoint: "/api/v1/ingest",
            body: { payload: normalized, metadata: meta },
          ))
          data = Services::ResponseInterpreter.interpret_ingest(res)

          event = data.is_a?(Hash) ? data : {}
          event["payload"] = normalized

          if @config.auto_block_on_block && Verdict.normalize(event) == Verdict::BLOCK
            queue_auto_block(meta)
          end
          event
        end

        private

        def attach_spec_validation(payload, meta)
          event = payload.is_a?(Hash) ? payload["event"] : nil
          method = event && event["method"]
          path   = event && event["path"]
          return unless method && path

          data = payload.is_a?(Hash) ? payload["data"] : nil
          headers = (data && data["headers"]) || {}
          query   = (data && data["query"])   || {}
          body    = data && data["body"]

          result = @spec.validate(method: method, path: path, headers: headers, query: query, body: body)
          meta["sdk_validation"] = result.to_json if result
        rescue => e
          @diag.warn("Event local validation error: #{e.message}")
        end

        def queue_auto_block(meta)
          ip      = meta["client_ip"]
          env_id  = meta["env_id"] || @env_id.call
          return unless ip
          @cache.set("ip:#{ip}", true, "Auto-blocked: BLOCK verdict")

          block_uc = @block
          env_id_provider = @env_id
          diag = @diag

          Thread.new do
            begin
              resolved = env_id
              if resolved.nil?
                5.times do
                  sleep 1
                  resolved = env_id_provider.call
                  break if resolved
                end
              end
              block_uc.block_ip(ip, resolved, "Auto-blocked: BLOCK verdict") if resolved
            rescue => e
              diag.error("auto-block failed: #{e.message}")
            end
          end
        end
      end
    end
  end
end
