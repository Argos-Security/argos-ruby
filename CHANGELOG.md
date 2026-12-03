# Changelog

All notable changes to `argos_sdk` are documented here. This project follows
[Semantic Versioning](https://semver.org/).

## [1.0.0] — 2026-12-03

### Added
- Rack middleware for Rails, Sinatra, Hanami, Roda, Cuba and Grape.
- Real-time ingestion with `ALLOW` / `BLOCK` normalisation and fail-open
  middleware semantics.
- Blocklist checks with an in-process TTL cache and auto-block on `BLOCK`.
- Exponential backoff retry and a fail-open circuit breaker.
- OpenAPI request validation attached to event metadata as `sdk_validation`.
- Flat-event normalisation to the strict v2 ingestion contract, with
  `ValidationError` naming any missing required field.
- Batch ingestion with the same normalisation.

### Fixed
- The gem now declares `required_ruby_version` and ships LICENSE/CHANGELOG.
- Ruby 3.4's bundled `erb` is declared as a test dependency so rspec starts.

[1.0.0]: https://github.com/Argos-Security/argos-ruby/releases/tag/v1.0.0
