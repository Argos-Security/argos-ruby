# Argos Security SDK for Ruby

[![CI](https://github.com/Argos-Security/argos-ruby/actions/workflows/ci.yml/badge.svg)](https://github.com/Argos-Security/argos-ruby/actions/workflows/ci.yml)

Real-time threat detection and blocklist enforcement for Rack-based Ruby apps.
The SDK ships every request to the Argos ingestion API, turns a `BLOCK` verdict
into a `403` before your app runs, and can cache/auto-block the offending IP.

It is plain Rack middleware, so it works with **Rails, Sinatra, Hanami, Roda,
Cuba and Grape** (any Rack stack), plus a zero-config Railtie for Rails.

---

## Install

```bash
gem install argos-sdk
```

Or add it to your Gemfile:

```ruby
gem "argos-sdk"
```

```bash
bundle install
```

Requires Ruby >= 3.1 and Rack >= 2.0.

---

## Quick start

```ruby
require "argos"

config = Argos::Config.new
config.api_key        = ENV.fetch("ARGOS_API_KEY")
# Required by the ingestion service (X-Environment-ID). Auto-detection is
# best-effort, so set it explicitly in production.
config.environment_id = ENV.fetch("ARGOS_ENVIRONMENT_ID")
config.auto_block_on_block = true

client = Argos::Client.new(config)

# The ergonomic flat event is normalised to the strict v2 shape.
event = client.ingest(
  "event_type" => "login",
  "user_id"    => "user123",
  "ip"         => "203.0.113.7",
)

if client.is_blocked_verdict?(event)
  warn "blocked: #{event["reason"] || event.dig("decision", "reason")}"
end
```

Sinatra / Rails / Roda:

```ruby
use Argos::Middleware, client: client, mode: :sync
```

`mode: :sync` waits for the verdict and blocks inline; `mode: :async` enqueues
the event and returns immediately.

### Verified local run

`tool/mock_argos_server.rb` is a small stand-in for the gateway (WEBrick, test
group dependency). `examples/middleware_demo.rb` drives the real Rack
middleware over real HTTP to that mock:

```bash
bundle exec ruby -Ilib examples/middleware_demo.rb
```

CI runs the same fixture as a standalone server for the Sinatra/Roda demo
apps (port and bind are optional):

```bash
ARGOS_MOCK_PORT=19099 BIND=127.0.0.1 bundle exec ruby tool/mock_argos_server.rb
```

Actual output:

```text
== benign POST
status:  200
verdict: ALLOW
body:    {"ok":true}

== XSS POST (fresh IP)
status:  403
verdict: BLOCK
reason:  xss detected (mock)
body:    {"error":"blocked","reason":"xss detected (mock)"}

== benign POST from the blocked IP (cache fast path)
status:  403
verdict: BLOCK
reason:  Auto-blocked: BLOCK verdict
body:    {"error":"blocked","reason":"Auto-blocked: BLOCK verdict"}
```

---

## Capabilities and proof

`bundle exec rspec` runs 52 examples.

| Capability | Implementation | Proving test |
|---|---|---|
| Real contract headers (`X-API-Key`, `X-Environment-ID`, no `Authorization`) | `adapters/http/net_http_transport.rb` | `spec/contract_spec.rb` → "sends X-API-Key and X-Environment-ID, never Authorization" |
| Flat event normalised to v2 (`event.type/method/path`, `actor.ip`) | `domain/events/event_normalizer.rb` | `spec/contract_spec.rb` → "normalises a flat event into the v2 shape the parser accepts" |
| Invalid event rejected client-side with the field name | `event_normalizer.rb` | `spec/contract_spec.rb` → three rejection examples |
| 403 `verdict: BLOCK` surfaced as a block | `services/response_interpreter.rb`, `models/verdict.rb` | `spec/contract_spec.rb` → "surfaces a 403 verdict:BLOCK as a block" |
| Batch events normalised | `use_cases/ingest_batch.rb` | `spec/contract_spec.rb` → "normalises flat events inside a batch" |
| Rack middleware blocks before the app | `middleware.rb` | `spec/middleware_spec.rb` → "blocks request if ingest returns BLOCK" |
| Sync vs async mode + verdict headers | `middleware.rb` | `spec/middleware_spec.rb` |
| Excluded paths | `middleware.rb` | `spec/middleware_spec.rb` → "skips excluded paths" |
| Auto-block on BLOCK | `use_cases/ingest_event.rb` | `spec/client_spec.rb` → "treats 403 on ingest as a BLOCK verdict and auto-blocks IP" |
| TTL blocklist cache | `domain/caching/blocklist_cache.rb` | `spec/core/blocklist_cache_spec.rb` |
| Circuit breaker | `domain/resilience/circuit_breaker.rb` | `spec/core/circuit_breaker_spec.rb` |
| Exponential backoff | `domain/resilience/retry_calculator.rb` | `spec/core/retry_calculator_spec.rb` |
| OpenAPI request validation | `domain/validation/openapi_validator.rb` | `spec/validation/spec_validator_spec.rb` |
| Metadata validation | `domain/validation/metadata_validator.rb` | `spec/validation/metadata_validator_spec.rb` |

---

## Middleware options

| Option | Default | Meaning |
|---|---|---|
| `client:` | required | `Argos::Client` instance |
| `mode:` | `:async` | `:sync` blocks inline; `:async` enqueues |
| `check_blocklist:` | `true` | Check the local cache before the app |
| `exclude_paths:` | health/metrics/favicon | Prefixes skipped entirely |
| `include_body:` | `true` | Inspect the request body |
| `include_headers:` | `true` | Send request headers |
| `identity_header:` | `X-User-ID` | Header used as the user id |

## Configuration

| Option | Default |
|---|---|
| `api_key` | required |
| `base_url` | `https://api.argossecops.com` |
| `environment_id` | auto-detected |
| `timeout` | `5.0` s |
| `max_retries` | `3` |
| `circuit_breaker_threshold` | `5` |
| `circuit_breaker_timeout` | `60` s |
| `blocklist_cache_ttl` | `60` s |
| `auto_block_on_block` | `true` |
| `queue_size` | `1000` |

---

## Limits

See [docs/limits.md](docs/limits.md). In short:

- Detection happens in the Argos service; there is no local ML.
- Set `environment_id` explicitly; a request issued before auto-detection
  completes omits `X-Environment-ID` and the real service rejects it.
- `:async` mode does not block the current request.
- The Rails Railtie is not covered by the unit suite (no Rails in CI); the
  Rack middleware it installs is tested.
- Sinatra and Roda smoke apps exist under `test-apps/` but are only run in CI
  with a live API key.

---

## Development

```bash
bundle install
bundle exec rspec
bundle exec ruby -Ilib bench/benchmark.rb
bundle exec ruby -Ilib examples/middleware_demo.rb
```

See [docs/architecture.md](docs/architecture.md),
[docs/verification.md](docs/verification.md),
[docs/benchmarks.md](docs/benchmarks.md).

## License

MIT. See [LICENSE](LICENSE). Copyright (C) 2026 Argos-Security <contact@argossecops.com>.
