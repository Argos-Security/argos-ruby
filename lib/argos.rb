# Argos Security SDK for Ruby.
#
# Hexagonal architecture:
#   • domain/        pure business logic, no I/O
#   • ports/         interfaces (inbound + outbound)
#   • application/   services + use cases composing the ports
#   • adapters/http/ concrete outbound port implementations (Net::HTTP)
#   • composition/   Argos::Client facade
#   • middleware     Rack-compatible driving adapter

require "argos/version"

# ─── Errors first — everything else may raise these ──────────────────────
require "argos/domain/errors/errors"

# ─── Configuration ──────────────────────────────────────────────────────
require "argos/domain/configuration/config"

# ─── Domain ─────────────────────────────────────────────────────────────
require "argos/domain/models/verdict"
require "argos/domain/resilience/circuit_breaker"
require "argos/domain/resilience/retry_calculator"
require "argos/domain/caching/blocklist_cache"
require "argos/domain/validation/openapi_spec"
require "argos/domain/validation/openapi_validator"
require "argos/domain/validation/metadata_validator"
require "argos/domain/events/event_normalizer"
require "argos/domain/events/payload_builder"

# ─── Ports ──────────────────────────────────────────────────────────────
require "argos/ports/outbound/clock"
require "argos/ports/outbound/diagnostics"
require "argos/ports/outbound/transport"
require "argos/ports/outbound/spec_source"

# ─── Application ────────────────────────────────────────────────────────
require "argos/application/services/response_interpreter"
require "argos/application/services/spec_validation_service"
require "argos/application/use_cases/ingest_event"
require "argos/application/use_cases/ingest_batch"
require "argos/application/use_cases/check_access"
require "argos/application/use_cases/block_entity"
require "argos/application/use_cases/get_decision"
require "argos/application/use_cases/detect_environment"
require "argos/application/use_cases/health_check"
require "argos/application/use_cases/event_queue"

# ─── Adapters ───────────────────────────────────────────────────────────
require "argos/adapters/http/net_http_transport"
require "argos/adapters/http/http_spec_source"

# ─── Composition (the public Client facade) ────────────────────────────
require "argos/composition/argos_client"

# ─── Middleware (Rack-compatible) ──────────────────────────────────────
require "argos/middleware"

if defined?(Rails)
  require "argos/railtie"
end

# ─── Backwards-compat aliases ───────────────────────────────────────────
module Argos
  Core = Module.new unless defined?(Core)
  Core.const_set(:CircuitBreaker,  Domain::Resilience::CircuitBreaker)  unless Core.const_defined?(:CircuitBreaker)
  Core.const_set(:RetryCalculator, Domain::Resilience::RetryCalculator) unless Core.const_defined?(:RetryCalculator)
  Core.const_set(:BlocklistCache,  Domain::Caching::BlocklistCache)     unless Core.const_defined?(:BlocklistCache)

  Validation = Module.new unless defined?(Validation)
  Validation.const_set(:MetadataValidator, Domain::Validation::MetadataValidator)        unless Validation.const_defined?(:MetadataValidator)
  Validation.const_set(:SpecValidator,     Application::Services::SpecValidationService) unless Validation.const_defined?(:SpecValidator)

  Utils = Module.new unless defined?(Utils)
  Utils.const_set(:PayloadBuilder, Domain::Events::PayloadBuilder) unless Utils.const_defined?(:PayloadBuilder)
end
