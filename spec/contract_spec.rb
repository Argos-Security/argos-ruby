require "spec_helper"
require "argos"
require "json"

# Contract tests that exercise the real NetHttpTransport (WebMock intercepts
# the socket) and validate the request the same way the ingestion service does:
# X-API-Key + X-Environment-ID, v2 event fields, 400 naming a missing field,
# 403 with verdict:BLOCK for a malicious event.

class NullSpecSourceForContract < Argos::Ports::Outbound::SpecSource
  def fetch; nil end
end

RSpec.describe "Ingestion contract" do
  let(:env_id) { "00000000-0000-0000-0000-000000000000" }
  let(:base)   { "http://localhost" }

  let(:config) do
    Argos::Config.new.tap do |c|
      c.api_key          = "test_key"
      c.base_url         = base
      c.environment_id   = env_id
      c.max_retries      = 0
      c.flush_interval   = 9999.0
      c.auto_block_on_block = false
    end
  end

  let(:transport) do
    breaker = Argos::Domain::Resilience::CircuitBreaker.new(
      config.circuit_breaker_threshold, config.circuit_breaker_timeout
    )
    Argos::Adapters::Http::NetHttpTransport.new(
      config: config,
      breaker: breaker,
      env_id_provider: -> { config.environment_id },
    )
  end

  let(:client) do
    Argos::Client.new(
      config,
      transport: transport,
      spec_source: NullSpecSourceForContract.new,
      diagnostics: Argos::Ports::Outbound::NullDiagnostics.new,
    )
  end

  # Mimics services/ingestion/internal/domain/event.go.
  def missing_payload_field(payload, metadata)
    return "payload" unless payload.is_a?(Hash)
    return "metadata.env_id" if metadata.is_a?(Hash) && metadata["env_id"].to_s.empty?

    event = payload["event"]
    return "event.type" unless event.is_a?(Hash)
    %w[type method path].each do |field|
      return "event.#{field}" if event[field].to_s.empty?
    end
    actor = payload["actor"]
    return "actor.ip" unless actor.is_a?(Hash) && !actor["ip"].to_s.empty?

    nil
  end

  def stub_ingest(captured)
    stub_request(:post, "#{base}/api/v1/ingest").to_return do |request|
      captured << request
      body    = JSON.parse(request.body)
      missing = missing_payload_field(body["payload"], body["metadata"])
      if missing
        { status: 400, body: { error: "missing required field: #{missing}" }.to_json,
          headers: { "Content-Type" => "application/json" } }
      elsif request.body.include?("<script") || request.body.downcase.include?("drop table")
        { status: 403, body: { verdict: "BLOCK", anomaly_score: 0.97,
                               event_id: "evt_block", reason: "xss detected" }.to_json,
          headers: { "Content-Type" => "application/json" } }
      else
        { status: 200, body: { verdict: "ALLOW", anomaly_score: 0.01,
                               event_id: "evt_allow" }.to_json,
          headers: { "Content-Type" => "application/json" } }
      end
    end
  end

  def headers_of(request)
    request.headers.each_with_object({}) do |(k, v), out|
      out[k.to_s.downcase] = Array(v).first
    end
  end

  it "sends X-API-Key and X-Environment-ID, never Authorization" do
    captured = []
    stub_ingest(captured)

    client.ingest({ "event_type" => "login", "user_id" => "u1", "ip" => "198.51.100.10" })

    headers = headers_of(captured.last)
    expect(headers["x-api-key"]).to eq("test_key")
    expect(headers["x-environment-id"]).to eq(env_id)
    expect(headers).not_to have_key("authorization")
  end

  it "normalises a flat event into the v2 shape the parser accepts" do
    captured = []
    stub_ingest(captured)

    client.ingest({ "event_type" => "login", "user_id" => "u1",
                    "ip" => "198.51.100.11", "user_agent" => "contract-test" })

    payload = JSON.parse(captured.last.body)["payload"]
    expect(payload["schema_version"]).to eq(2)
    expect(payload["event"]["type"]).to eq("login")
    expect(payload["event"]["method"]).to eq("POST")
    expect(payload["event"]["path"]).to eq("/")
    expect(payload["event"]["timestamp"]).not_to be_empty
    expect(payload["actor"]["ip"]).to eq("198.51.100.11")
    expect(payload["actor"]["user_id"]).to eq("u1")
    expect(payload["actor"]["ua"]).to eq("contract-test")
  end

  it "passes an already-structured v2 event through" do
    captured = []
    stub_ingest(captured)

    client.ingest({
      "schema_version" => 2,
      "event" => { "type" => "purchase", "method" => "POST", "path" => "/pay" },
      "actor" => { "ip" => "198.51.100.12", "user_id" => "u2" },
      "data"  => { "body" => '{"amount":10}' },
    })

    payload = JSON.parse(captured.last.body)["payload"]
    expect(payload["event"]["type"]).to eq("purchase")
    expect(payload["actor"]["ip"]).to eq("198.51.100.12")
  end

  it "surfaces a 403 verdict:BLOCK as a block, not a generic error" do
    captured = []
    stub_ingest(captured)

    event = client.ingest({ "event_type" => "login", "ip" => "198.51.100.13",
                            "body" => "<script>alert(1)</script>" })

    expect(event["verdict"]).to eq("BLOCK")
    expect(event["reason"]).to eq("xss detected")
    expect(client.is_blocked_verdict?(event)).to be true
  end

  it "rejects a flat event without event_type before sending" do
    captured = []
    stub_ingest(captured)

    expect { client.ingest({ "user_id" => "u1" }) }
      .to raise_error(Argos::ValidationError, /event\.type/)

    expect(captured).to be_empty
  end

  it "names the missing field in a malformed structured event" do
    captured = []
    stub_ingest(captured)

    expect do
      client.ingest({ "event" => { "method" => "POST", "path" => "/" },
                      "actor" => { "ip" => "198.51.100.14" } })
    end.to raise_error(Argos::ValidationError, /event\.type/)

    expect(captured).to be_empty
  end

  it "names actor.ip when it cannot be derived" do
    captured = []
    stub_ingest(captured)

    expect do
      client.ingest({ "event" => { "type" => "login", "method" => "POST", "path" => "/" } })
    end.to raise_error(Argos::ValidationError, /actor\.ip/)

    expect(captured).to be_empty
  end

  it "normalises flat events inside a batch" do
    captured = []
    stub_request(:post, "#{base}/api/v1/ingest/batch").to_return do |request|
      captured << request
      { status: 200, body: { event_ids: ["a"] }.to_json,
        headers: { "Content-Type" => "application/json" } }
    end

    client.ingest_batch([{ "event_type" => "login", "ip" => "198.51.100.15" }])

    events = JSON.parse(captured.last.body)["events"]
    expect(events.first["payload"]["event"]["type"]).to eq("login")
    expect(events.first["payload"]["actor"]["ip"]).to eq("198.51.100.15")
  end
end
