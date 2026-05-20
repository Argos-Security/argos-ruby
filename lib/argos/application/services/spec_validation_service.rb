module Argos
  module Application
    module Services
      # Application service: cached OpenAPI document + delegation to the
      # pure `OpenApiValidator`. Fails open.
      class SpecValidationService
        def initialize(source:, ttl: 3600.0, clock: nil, diagnostics: nil)
          @source = source
          @ttl    = ttl
          @clock  = clock || Ports::Outbound::SystemClock.new
          @diag   = diagnostics || Ports::Outbound::StderrDiagnostics.new
          @spec       = nil
          @last_fetch = nil
          @mutex      = Mutex.new
        end

        def loaded?;     !@spec.nil? end
        def last_fetch;  @last_fetch end
        def path_count;  @spec ? @spec.paths.size : 0 end

        # Eagerly fetch the spec in a background thread.
        def initialize_async
          Thread.new do
            begin
              fetch_and_load
            rescue => e
              @diag.warn("Spec validator will retry/initialize on demand: #{e.message}")
            end
          end
        end

        # Returns the validator result hash, or `nil` when the spec is not
        # loaded (callers treat as "skipped").
        def validate(method:, path:, headers: {}, query: {}, body: nil)
          ensure_fresh
          return nil unless @spec
          Domain::Validation::OpenApiValidator.validate(
            @spec,
            method:  method,
            path:    path,
            headers: headers,
            query:   query,
            body:    body,
          )
        rescue => e
          @diag.warn("Spec validation error: #{e.message}")
          nil
        end

        private

        def ensure_fresh
          stale = @spec.nil? || @last_fetch.nil? || (@clock.now - @last_fetch) > @ttl
          return unless stale
          begin
            fetch_and_load
          rescue => e
            @diag.warn("Background spec refresh failed: #{e.message}")
            @last_fetch = @clock.now - @ttl + 300 # retry in ~5 min
          end
        end

        def fetch_and_load
          raw = @source.fetch
          parsed = Domain::Validation::OpenApiSpec.parse(raw)
          raise "fetched empty openapi spec" if parsed.nil?
          @mutex.synchronize do
            @spec = parsed
            @last_fetch = @clock.now
          end
          @diag.info("OpenAPI spec loaded (#{parsed.paths.size} paths)")
        end
      end
    end
  end
end
