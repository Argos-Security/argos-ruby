require "spec_helper"
require "argos"
require "json"

# Targets `Argos::Client` through the public API + a stub transport —
# no WebMock, no patching of private internals.

class MemoryTransport < Argos::Ports::Outbound::Transport
  attr_reader :sent
  def initialize(responses = {})
    @sent      = []
    @responses = responses
  end
  def send(request)
    @sent << request
    @responses.each do |key, res|
      return res if request.endpoint.include?(key)
    end
    Argos::Ports::Outbound::TransportResponse.new(status: 200, body: "{}")
  end
end

class NullSpecSourceForClient < Argos::Ports::Outbound::SpecSource
  def fetch; nil end
end

RSpec.describe Argos::Client do
  let(:config) do
    Argos::Config.new.tap do |c|
      c.api_key = "test_key"
      c.environment_id = "00000000-0000-0000-0000-000000000000"
      c.max_retries = 0
      c.flush_interval = 9999.0   # don't auto-flush during tests
    end
  end

  def make_client(transport)
    described_class.new(
      config,
      transport: transport,
      spec_source: NullSpecSourceForClient.new,
      diagnostics: Argos::Ports::Outbound::NullDiagnostics.new,
    )
  end

  it "returns allowed verdict on successful ingest" do
    t = MemoryTransport.new(
      "/ingest" => Argos::Ports::Outbound::TransportResponse.new(
        status: 200,
        body: { id: "ev1", signal: "ALLOW" }.to_json,
      ),
    )
    client = make_client(t)
    event  = client.ingest({ "event_type" => "login", "user_id" => "u1", "ip" => "203.0.113.5" })
    expect(event["signal"]).to eq("ALLOW")
  end

  it "treats 403 on ingest as a BLOCK verdict and auto-blocks IP" do
    t = MemoryTransport.new(
      "/ingest" => Argos::Ports::Outbound::TransportResponse.new(
        status: 403,
        body: { id: "ev2", signal: "BLOCK" }.to_json,
      ),
      "/admin/blocklist" => Argos::Ports::Outbound::TransportResponse.new(
        status: 200, body: "{}",
      ),
    )
    client = make_client(t)
    event  = client.ingest({ "event_type" => "login", "user_id" => "u1" }, { "client_ip" => "1.2.3.4" })
    expect(event["signal"]).to eq("BLOCK")

    # Auto-block populates the local cache immediately (sync).
    sleep 0.05  # let the background block_ip thread record cache.set
    blocked, _ = client.is_blocked?("1.2.3.4")
    expect(blocked).to be true
  end

  describe "Verdict.normalize (fail-open behaviour)" do
    it "with an empty hash returns ''" do
      expect(Argos::Verdict.normalize({})).to eq("")
    end

    it "with a status-only response returns ''" do
      expect(Argos::Verdict.normalize({ "status" => "ok" })).to eq("")
    end

    it "with signal=ALLOW returns ALLOW" do
      expect(Argos::Verdict.normalize({ "signal" => "ALLOW" })).to eq("ALLOW")
    end

    it "preserves BLOCK from decision.verdict" do
      ev = { "decision" => { "verdict" => "BLOCK" } }
      expect(Argos::Verdict.normalize(ev)).to eq("BLOCK")
    end

    it "with nil returns ''" do
      expect(Argos::Verdict.normalize(nil)).to eq("")
    end
  end
end
