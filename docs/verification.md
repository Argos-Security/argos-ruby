# Verification

```bash
bundle install
bundle exec rspec                 # 52 examples
bundle exec ruby -Ilib examples/middleware_demo.rb
```

CI (`.github/workflows/ci.yml`) runs the suite on Ruby 3.1–3.4, checks every
library file with `ruby -wc`, builds the gem, and boots the Sinatra/Roda demo
apps for a smoke + BLOCK test.

The integration job is hermetic: it starts `tool/mock_argos_server.rb` and
points the demos at it with `ARGOS_BASE_URL`. It deliberately does **not** use
the public gateway. Without an explicit base URL, the SDK's synchronous
bootstrap (spec fetch, environment detection, ingest retries at 5 s per
attempt) blocks the first request for far longer than a health probe waits,
which is what made the first CI run fail with `000` on `/`.

## Test inventory

| File | Examples cover |
|---|---|
| `spec/client_spec.rb` | ingest allow/block, auto-block, verdict normalisation |
| `spec/contract_spec.rb` | real `NetHttpTransport` + WebMock: headers, flat→v2 normalisation, structured pass-through, `verdict:BLOCK` surfacing, client-side rejection, batch normalisation |
| `spec/middleware_spec.rb` | excluded paths, blocklist block, sync allow/block, headers, async mode |
| `spec/core/blocklist_cache_spec.rb` | TTL hit/miss/expiry/invalidate |
| `spec/core/circuit_breaker_spec.rb` | threshold, reset, half-open |
| `spec/core/retry_calculator_spec.rb` | exponential growth, cap, jitter |
| `spec/validation/metadata_validator_spec.rb` | length, IP, UUID, timestamp rules |
| `spec/validation/spec_validator_spec.rb` | OpenAPI fetch/cache and violation taxonomy |

## Strict contract stub

`spec/contract_spec.rb` uses the real `NetHttpTransport`, with WebMock
intercepting the socket. The stub:

- checks `X-API-Key` and `X-Environment-ID`, and rejects `Authorization`;
- parses the body and returns `400` naming the first missing v2 field;
- returns `403 {"verdict":"BLOCK","reason":"xss detected"}` for a malicious
  body.

That stub is what proves the payload is parseable, rather than merely
accepted by a permissive double.

## Not verified

- A live Argos service (needs an API key and network).
- The Rails Railtie against a real Rails app — CI has no Rails dependency.
  The middleware it installs is covered by `middleware_spec.rb`.
- Hanami/Cuba/Grape have no dedicated fixture; they use the same Rack
  middleware.
