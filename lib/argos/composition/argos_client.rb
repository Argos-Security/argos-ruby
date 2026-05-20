module Argos
  # Composition root + facade. Wires every domain piece and every use
  # case behind a single, friendly surface for host apps and middleware.
  class Client
    attr_reader :config, :spec_validator

    def initialize(config, transport: nil, spec_source: nil, clock: nil, diagnostics: nil)
      @config       = config
      @env_id_mutex = Mutex.new
      @diag         = diagnostics || Ports::Outbound::StderrDiagnostics.new
      clock         ||= Ports::Outbound::SystemClock.new
      breaker       = Domain::Resilience::CircuitBreaker.new(
        @config.circuit_breaker_threshold,
        @config.circuit_breaker_timeout,
      )
      cache = Domain::Caching::BlocklistCache.new(ttl: @config.blocklist_cache_ttl)

      env_provider = -> { environment_id }
      env_setter   = ->(v) {
        @env_id_mutex.synchronize { @config.environment_id = v }
      }

      @transport = transport || Adapters::Http::NetHttpTransport.new(
        config: @config, breaker: breaker, env_id_provider: env_provider,
      )

      @spec_validator = Application::Services::SpecValidationService.new(
        source:      spec_source || Adapters::Http::HttpSpecSource.new(transport: @transport),
        ttl:         @config.spec_cache_ttl,
        clock:       clock,
        diagnostics: @diag,
      )

      @block_uc = Application::UseCases::BlockEntity.new(transport: @transport)
      @ingest_uc = Application::UseCases::IngestEvent.new(
        config: @config, transport: @transport, spec: @spec_validator,
        cache: cache, breaker: breaker, block: @block_uc,
        diagnostics: @diag, env_id_provider: env_provider,
      )
      @batch_uc        = Application::UseCases::IngestBatch.new(transport: @transport, env_id_provider: env_provider)
      @check_access_uc = Application::UseCases::CheckAccess.new(transport: @transport, cache: cache, breaker: breaker)
      @decision_uc     = Application::UseCases::GetDecision.new(transport: @transport)
      @detect_env_uc   = Application::UseCases::DetectEnvironment.new(
        transport: @transport, set_env: env_setter, get_env: env_provider, diagnostics: @diag,
      )
      @health_uc       = Application::UseCases::HealthCheck.new(transport: @transport)
      @queue_uc        = Application::UseCases::EventQueue.new(
        config: @config, ingest: @ingest_uc, batch: @batch_uc, diagnostics: @diag,
      )

      # Fire-and-forget bootstrap — parity with Go/Rust/Python.
      Thread.new { @detect_env_uc.execute }
      @spec_validator.initialize_async
    end

    def environment_id
      @env_id_mutex.synchronize { @config.environment_id }
    end

    # ─── Public API ─────────────────────────────────────────────────────
    def ingest(payload, metadata = nil);            @ingest_uc.execute(payload, metadata) end
    def ingest_batch(payloads, metadatas = nil);    @batch_uc.execute(payloads, metadatas) end
    def get_decision(event_id);                     @decision_uc.execute(event_id) end

    def queue_event(payload, metadata = nil);       @queue_uc.enqueue(payload, metadata) end
    def flush_queue;                                @queue_uc.flush end

    def is_blocked?(ip);                            @check_access_uc.is_ip_blocked(ip) end
    def is_user_blocked?(user_id);                  @check_access_uc.is_user_blocked(user_id) end
    def check_access(ip: nil, user_id: nil);        @check_access_uc.check_access(ip: ip, user_id: user_id) end

    def block_ip(ip, env_id, reason = nil);         @block_uc.block_ip(ip, env_id, reason) end
    def block_user(user_id, env_id, reason = nil);  @block_uc.block_user(user_id, env_id, reason) end
    def unblock(entry_id);                          @block_uc.unblock(entry_id) end
    def list_blocklist;                             @block_uc.list end

    def health_check;                               @health_uc.execute end

    # ─── Verdict helpers (used by middleware) ────────────────────────────
    def normalize_verdict(event); Verdict.normalize(event) end
    def is_blocked_verdict?(event); Verdict.block?(Verdict.normalize(event)) end
  end
end
