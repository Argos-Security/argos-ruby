# Architecture

The gem uses a hexagonal (ports and adapters) layout:

```
lib/argos/
  domain/        pure logic — config, verdict, blocklist cache, circuit
                 breaker, retry, metadata validation, OpenAPI validator,
                 event normaliser, payload builder
  ports/         outbound interfaces — Transport, SpecSource, Clock,
                 Diagnostics
  application/   use cases — ingest, batch, block, check access, decision,
                 environment detection, health, event queue; services —
                 response interpreter, spec validation
  adapters/      Net::HTTP transport and HTTP spec source
  composition/   Argos::Client facade wiring everything
  middleware.rb  Rack middleware
  railtie.rb     Rails integration
```

## Sync request flow

1. `Argos::Middleware#call` skips `exclude_paths`.
2. Extracts IP/user id, checks the blocklist cache.
3. Reads and re-buffers the body so the downstream Rack app can read it.
4. `PayloadBuilder` builds the v2 payload.
5. `IngestEvent` normalises metadata and payload, validates, attaches
   `sdk_validation`, POSTs `{payload, metadata}`.
6. `203`/`BLOCK` → `403` response with `x-argos-verdict` and
   `x-argos-reason`; `ALLOW` continues with the verdict header.
7. Any exception is swallowed (fail-open).

## The ingestion contract

The service requires `X-API-Key` and `X-Environment-ID`, and parses
`payload.event.{type,method,path}` and `payload.actor.ip`. It responds with
`{verdict, anomaly_score, event_id, reason}` and HTTP 403 for `BLOCK`.

`Domain::Events::EventNormalizer.normalize_payload` is the single enforcement
point. It accepts the strict shape or a flat event (`event_type`, `user_id`,
`ip`, `body`, ...), defaults method/path/ip, and raises
`Argos::ValidationError` naming the missing field if it cannot produce a valid
event.

## Middleware and Rails

`Argos::Middleware` is a normal Rack middleware, so the same object is used by
Rails, Sinatra, Hanami, Roda, Cuba and Grape. `Argos::Railtie` only exists to
read `Rails.application.config.argos` and insert the middleware after
`ActionDispatch::RequestId`; it does not change the request path.

## Async queue

`Application::UseCases::EventQueue` is an in-process bounded queue flushed on a
timer (single `/ingest` or batched `/ingest/batch`). It is not durable.
