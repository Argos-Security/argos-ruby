# Argos Ruby SDK

The official Argos Security SDK for the Ruby ecosystem. This SDK provides real-time threat detection, automated IP blocking, and malicious payload interception (like XSS and SQLi) across **all major Rack-based Ruby web frameworks**.

## Installation

Add this line to your application's Gemfile:

```ruby
gem 'argos_sdk'
```

And then execute:

```bash
$ bundle install
```

## Supported Frameworks

Because the Argos Ruby SDK is built on top of standard **Rack Middleware**, it supports almost any Ruby web framework out of the box, including:

*   **Ruby on Rails**
*   **Sinatra**
*   **Hanami**
*   **Roda**
*   **Cuba**
*   **Grape**

---

## Configuration

First, initialize the `Argos::Client` with your API Key:

```ruby
require 'argos'

config = Argos::Config.new
config.api_key = ENV['ARGOS_API_KEY']
config.auto_block_on_block = true

client = Argos::Client.new(config)
```

## Integration Examples

### 1. Ruby on Rails

For Rails applications, the SDK provides a zero-configuration Railtie. Simply set your API key in your environment variables or in an initializer.

**`config/initializers/argos.rb`:**
```ruby
Rails.application.config.argos.api_key = ENV['ARGOS_API_KEY']
# Optional: Set mode to :sync or :async
Rails.application.config.argos.mode = :sync
```
The SDK will automatically inject its middleware into your Rails stack.

### 2. Sinatra

Use the `Argos::Middleware` in your `app.rb` or `config.ru`:

```ruby
require 'sinatra'
require 'argos'

config = Argos::Config.new
config.api_key = ENV['ARGOS_API_KEY']
client = Argos::Client.new(config)

use Argos::Middleware, client: client, mode: :sync

get '/' do
  "Protected by Argos!"
end
```

### 3. Hanami

In a Hanami application, you can add the middleware to your app's config.

**`config/app.rb`:**
```ruby
require "hanami"
require "argos"

module MyApp
  class App < Hanami::App
    config.middleware.use(
      Argos::Middleware,
      client: Argos::Client.new(Argos::Config.new.tap { |c| c.api_key = ENV['ARGOS_API_KEY'] }),
      mode: :sync
    )
  end
end
```

### 4. Roda / Cuba

Any standard Rack builder setup can mount the middleware:

```ruby
require 'roda'
require 'argos'

client = Argos::Client.new(Argos::Config.new.tap { |c| c.api_key = ENV['ARGOS_API_KEY'] })

class App < Roda
  use Argos::Middleware, client: client, mode: :sync

  route do |r|
    r.root do
      "Hello from Roda!"
    end
  end
end
```

## Middleware Options

The `Argos::Middleware` accepts several options:

*   **`client`**: (Required) The `Argos::Client` instance.
*   **`mode`**: `:sync` (Wait for Argos verdict to block instantly) or `:async` (Fire-and-forget ingestion, no added latency). Default: `:async`.
*   **`check_blocklist`**: Check the local cache for previously blocked IPs on every request. Default: `true`.
*   **`exclude_paths`**: Array of paths to skip entirely (e.g., `['/health', '/metrics']`).
*   **`include_body`**: Whether to inspect the request body for payloads. Default: `true`.

## Features

*   **Zero-Latency Async Mode**: Ingest telemetry without blocking the main request thread.
*   **In-Memory Blocklist Cache**: Automatically caches blocked IPs to enforce a lightning-fast block wall at the edge.
*   **Exponential Backoff**: Reliable retry mechanism if the Argos API is temporarily unreachable.
*   **Circuit Breaker**: Prevents your application from hanging if the API goes completely down. Fail-open architecture guarantees 100% uptime for your app.

---

## 🎮 Demo: Todo App

A working Sinatra-based demo lives in [`todo/`](todo/) — protected by Argos middleware in **sync mode** with **auto-block on BLOCK verdict**.

### Run it

```bash
cd todo
bundle install
ARGOS_API_KEY=your_key bundle exec rackup -p 4567
```

Then open [http://localhost:4567](http://localhost:4567) and try:

| Input | Expected |
|---|---|
| `Buy milk` | ✅ Saved |
| `<script>alert('xss')</script>` | 🚫 Blocked with `403` and `X-Argos-Verdict: BLOCK` |
| `'; DROP TABLE users; --` | 🚫 Blocked |

### Admin endpoints (dev only)

The demo exposes a few helpers:

```bash
# List all blocked IPs / users
curl http://localhost:4567/api/argos/blocklist

# Unblock a specific entry
curl -X DELETE http://localhost:4567/api/argos/blocklist/<entry_id>

# Nuclear: unblock everyone
curl -X DELETE http://localhost:4567/api/argos/blocklist

# OpenAPI spec validator status
curl http://localhost:4567/api/argos/spec-status

# Manually run a spec validation
curl -X POST http://localhost:4567/api/argos/validate \
  -H "content-type: application/json" \
  -d '{"method":"POST","path":"/api/todos","body":"{\"text\":\"hi\"}"}'
```

### 🧠 OpenAPI Spec Validation

The SDK fetches your OpenAPI document from `/api/v1/spec` on startup and
caches it for 1 hour. Every outbound `ingest()` call is validated locally
against the spec; the result is attached to the event's metadata under
`sdk_validation`.

Violation taxonomy (matches all other Argos SDKs):

| `type` | Severity | When |
|---|---|---|
| `UNKNOWN_ROUTE` | 80 | No path in the spec matches `method + path` |
| `MISSING_PARAM` | 60 | Required parameter missing |
| `INVALID_BODY` | 50 | Body is not valid JSON |
| `TYPE_MISMATCH` | 30 | Path/query param type check fails |

Validation **never blocks** ingestion — any error during fetch/parse/validate
is logged and the event is sent unmodified.

---

## 🧪 Running Tests

```bash
bundle install
bundle exec rspec
```
