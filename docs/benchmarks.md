# Benchmarks

```bash
bundle exec ruby -Ilib bench/benchmark.rb
```

In-process only (no network). Each case is warmed up, then measured over
100,000 iterations with `Process::CLOCK_MONOTONIC`.

## Recorded run

Environment: Ruby 3.4.13, Linux x86_64.

| Case | ns/op | M ops/s |
|---|---:|---:|
| Blocklist cache hit | 766 | 1.3 |
| Payload builder (middleware) | 3 570 | 0.3 |
| `normalize_payload` (flat→v2) | 4 347 | 0.2 |
| Retry delay calculation | 331 | 3.0 |

## Interpretation

- A cache hit is well under a millisecond (the README's "lightning-fast block
  wall" is about avoiding an HTTP round-trip, not a hard latency promise).
- The payload builder and normaliser allocate hashes and copy strings; they
  are the dominant SDK cost per request. Network latency is not included.
- Async mode is "zero added latency" only in the sense that it does not wait
  for the API: the enqueue itself still does the packet construction above.
- These are micro-benchmarks, not a throughput or capacity plan.
