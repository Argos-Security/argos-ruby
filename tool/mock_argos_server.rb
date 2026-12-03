# Minimal stand-in for the Argos gateway, used by the README demo and local
# smoke tests. Dependency-free apart from WEBrick (a test-group dependency).
#
# It implements only the endpoints the SDK calls and classifies a body as
# malicious when it contains `<script` or `DROP TABLE` (case-insensitive).
# This is a fixture, not a security product.

require "webrick"
require "json"

module ArgosMock
  ENV_ID = "00000000-0000-0000-0000-000000000000".freeze

  module_function

  # Returns [server, thread]. Call `server.shutdown` when done.
  def start(port: 19099, bind: "127.0.0.1")
    blocked = {}
    server = WEBrick::HTTPServer.new(
      Port: port,
      BindAddress: bind,
      Logger: WEBrick::Log.new(File::NULL),
      AccessLog: [],
    )

    server.mount_proc "/" do |req, res|
      res["Content-Type"] = "application/json"
      body = req.body.to_s

      case [req.request_method, req.path]
      when ["GET", "/api/v1/me"]
        res.status = 200
        res.body = { environment_id: ENV_ID }.to_json
      when ["GET", "/api/v1/spec"]
        res.status = 200
        res.body = {
          spec: {
            openapi: "3.0.0",
            paths: {
              "/api/todos" => {
                "get"  => { "responses" => { "200" => { "description" => "ok" } } },
                "post" => { "responses" => { "200" => { "description" => "ok" } } },
              },
            },
          },
        }.to_json
      when ["POST", "/api/v1/ingest"]
        malicious = body.downcase.include?("<script") || body.downcase.include?("drop table")
        if malicious
          res.status = 403
          res.body = { id: "evt_1", verdict: "BLOCK", anomaly_score: 0.97,
                       reason: "xss detected (mock)" }.to_json
        else
          res.status = 200
          res.body = { id: "evt_2", verdict: "ALLOW", anomaly_score: 0.01 }.to_json
        end
      when ["GET", "/api/v1/admin/blocklist/ip/check"]
        ip = req.query["ip"].to_s
        res.status = 200
        res.body = { blocked: blocked.key?(ip), reason: "auto-blocked by demo" }.to_json
      when ["POST", "/api/v1/admin/blocklist"]
        parsed = JSON.parse(body) rescue {}
        blocked[parsed["value"].to_s] = true if parsed["type"] == "ip"
        res.status = 200
        res.body = { id: "blk_#{blocked.size}" }.to_json
      when ["GET", "/api/v1/admin/blocklist"]
        res.status = 200
        res.body = { items: blocked.keys.map { |ip|
          { id: "blk_#{ip}", type: "ip", value: ip, reason: "auto-blocked by demo" }
        } }.to_json
      when ["DELETE", "/api/v1/admin/blocklist"]
        blocked.clear
        res.status = 200
        res.body = { ok: true }.to_json
      else
        if req.request_method == "DELETE" && req.path.start_with?("/api/v1/admin/blocklist/")
          blocked.delete(req.path.split("/").last.sub("blk_", ""))
          res.status = 200
          res.body = { ok: true }.to_json
        else
          res.status = 404
          res.body = { error: "not found", path: req.path }.to_json
        end
      end
    end

    thread = Thread.new { server.start }
    sleep 0.2
    [server, thread]
  end
end

# Standalone mode, used by the CI integration job (and handy locally):
#
#   ARGOS_MOCK_PORT=19099 BIND=127.0.0.1 ruby tool/mock_argos_server.rb
#
# The port comes from ARGOS_MOCK_PORT, not PORT: `PORT` is what Rack servers
# and the demo apps read, and the two must be able to differ.
# Prints a ready line once the socket is accepting connections so the caller
# can wait on it instead of sleeping.
if __FILE__ == $PROGRAM_NAME
  require "socket"

  port = Integer(ENV.fetch("ARGOS_MOCK_PORT", "19099"))
  bind = ENV.fetch("BIND", "127.0.0.1")

  mock, thread = ArgosMock.start(port: port, bind: bind)

  # Wait until the socket actually accepts before announcing readiness.
  ready = false
  40.times do
    begin
      TCPSocket.new(bind, port).close
      ready = true
      break
    rescue SystemCallError
      sleep 0.1
    end
  end

  unless ready
    warn "mock argos gateway failed to bind #{bind}:#{port}"
    exit 1
  end

  $stdout.puts("mock argos gateway listening on http://#{bind}:#{port}")
  $stdout.flush

  trap("INT")  { mock.shutdown }
  trap("TERM") { mock.shutdown }
  thread.join
end
