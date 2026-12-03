# End-to-end demo of the Rack middleware against a local mock gateway.
#
#   bundle exec ruby -Ilib examples/middleware_demo.rb
#
# This performs real HTTP calls from the SDK to tool/mock_argos_server.rb, so
# it exercises the transport, the v2 payload, the verdict handling and the
# auto-block fast path without a live API key.

require "rack"
require_relative "../tool/mock_argos_server"
require "argos"

port = 19_099
server, _thread = ArgosMock.start(port: port)
at_exit { server.shutdown }

config = Argos::Config.new
config.api_key         = "demo-key"
config.base_url        = "http://127.0.0.1:#{port}"
config.environment_id  = ArgosMock::ENV_ID
config.auto_block_on_block = true
config.flush_interval  = 9999.0

client = Argos::Client.new(config)

app = Rack::Builder.new do
  use Argos::Middleware, client: client, mode: :sync
  run lambda { |_env|
    [200, { "content-type" => "application/json" }, ['{"ok":true}']]
  }
end
request = Rack::MockRequest.new(app)

def show(label, response)
  puts "== #{label}"
  puts "status:  #{response.status}"
  puts "verdict: #{response.headers['x-argos-verdict']}"
  reason = response.headers["x-argos-reason"]
  puts "reason:  #{reason}" if reason
  puts "body:    #{response.body}"
  puts
end

show(
  "benign POST",
  request.post("/api/todos",
    input: '{"text":"Buy milk"}',
    "CONTENT_TYPE" => "application/json",
    "HTTP_X_FORWARDED_FOR" => "198.51.100.10"),
)

show(
  "XSS POST (fresh IP)",
  request.post("/api/todos",
    input: '{"text":"<script>alert(1)</script>"}',
    "CONTENT_TYPE" => "application/json",
    "HTTP_X_FORWARDED_FOR" => "198.51.100.7"),
)

show(
  "benign POST from the blocked IP (cache fast path)",
  request.post("/api/todos",
    input: '{"text":"Buy milk"}',
    "CONTENT_TYPE" => "application/json",
    "HTTP_X_FORWARDED_FOR" => "198.51.100.7"),
)
