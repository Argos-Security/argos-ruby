# Limits

## Detection

- Verdicts come from the Argos service; the gem does not detect threats
  locally.
- Middleware fails open: timeouts, 5xx, bad JSON and transport errors never
  block the host app. An outage means requests are not inspected.
- `auto_block_on_block` trusts the verdict. A false positive can block a
  legitimate IP until the cache TTL or dashboard entry expires.

## Contract

- `X-Environment-ID` is required. Auto-detection via `/api/v1/me` is
  asynchronous; a request issued before it completes omits the header and is
  rejected by the real service. Set `Config#environment_id` explicitly.
- Payloads must be v2. Flat events are normalised; a flat event without an
  event type, or a structured event missing `event.type`/`method`/`path`/
  `actor.ip`, raises `Argos::ValidationError` before any HTTP call.
- `verdict` is the authoritative response field; `signal` is accepted for
  backwards compatibility only.

## Runtime

- `:async` mode does not block the current request; malicious traffic may pass
  once before a cached blocklist entry stops it.
- The async queue is in-process, bounded and not durable; a crash loses queued
  events.
- Body inspection buffers the body in memory; there is no streaming.
- `exclude_paths` is prefix-based, so `/health` also excludes `/healthz`.

## Framework coverage

- The middleware is plain Rack and is unit-tested with `rack-test`.
- The Rails Railtie is not exercised in CI; it is a thin configuration wrapper
  over the tested middleware.
- Sinatra and Roda have runnable fixtures under `test-apps/`; their smoke jobs
  need the live API key secret.
- Hanami, Cuba and Grape have no dedicated fixture.

## Packaging

- The gem is private and versioned at 1.0.0. Release is a deliberate tag-only
  action; do not publish from a pull request.
