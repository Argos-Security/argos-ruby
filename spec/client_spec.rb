require "spec_helper"
require "argos"

RSpec.describe Argos::Client do
  let(:config) { Argos::Config.new.tap { |c| c.api_key = "test_key"; c.base_url = "http://localhost:8080" } }
  let(:client) { described_class.new(config) }

  before do
    stub_request(:get, "http://localhost:8080/api/v1/me").to_return(body: { environment_id: "env1" }.to_json)
    allow_any_instance_of(Argos::Client).to receive(:environment_id).and_return("env1")
  end

  it "returns allowed verdict on successful ingest" do
    stub_request(:post, "http://localhost:8080/api/v1/ingest")
      .to_return(status: 200, body: { id: "ev1", signal: "ALLOW", decision: { verdict: "ALLOW" } }.to_json)

    event = client.ingest({ "test" => "payload" })
    expect(event["signal"]).to eq("ALLOW")
  end

  it "auto-blocks IP on BLOCK verdict" do
    stub_request(:post, "http://localhost:8080/api/v1/ingest")
      .to_return(status: 403, body: { id: "ev2", signal: "BLOCK" }.to_json)

    stub_request(:post, "http://localhost:8080/api/v1/admin/blocklist")
      .to_return(status: 200, body: {}.to_json)

    event = client.ingest({ "test" => "payload" }, { "client_ip" => "1.2.3.4" })
    expect(event["signal"]).to eq("BLOCK")

    # verify local cache updated immediately
    blocked, _ = client.is_blocked?("1.2.3.4")
    expect(blocked).to be true
  end

  describe "#parse_event (fail-open behaviour)" do
    subject { client.send(:parse_event, response) }

    context "with an empty hash" do
      let(:response) { {} }
      it "does NOT synthesise a BLOCK verdict" do
        expect(subject["signal"]).not_to eq("BLOCK")
      end
    end

    context "with a status-only response" do
      let(:response) { { "status" => "ok" } }
      it "returns the response as-is, not BLOCK" do
        expect(subject["signal"]).not_to eq("BLOCK")
        expect(subject["status"]).to eq("ok")
      end
    end

    context "with signal only (no id)" do
      let(:response) { { "signal" => "ALLOW" } }
      it "returns the response unchanged" do
        expect(subject["signal"]).to eq("ALLOW")
      end
    end

    context "with camelCase eventId" do
      let(:response) { { "eventId" => "abc123", "signal" => "ALLOW" } }
      it "returns the response unchanged" do
        expect(subject["eventId"]).to eq("abc123")
        expect(subject["signal"]).to eq("ALLOW")
      end
    end

    context "with a legitimate BLOCK response (403 body)" do
      let(:response) { { "signal" => "BLOCK", "decision" => { "verdict" => "BLOCK" } } }
      it "preserves the BLOCK signal" do
        expect(subject["signal"]).to eq("BLOCK")
      end
    end

    context "with nil" do
      let(:response) { nil }
      it "returns an empty hash" do
        expect(subject).to eq({})
      end
    end
  end

  describe "circuit breaker on 5xx" do
    before do
      stub_request(:post, "http://localhost:8080/api/v1/ingest")
        .to_return(status: 500, body: "Internal Server Error")
      allow(config).to receive(:max_retries).and_return(0)
    end

    it "does not record success on a 500 response" do
      cb = client.instance_variable_get(:@circuit_breaker)
      expect(cb).not_to receive(:record_success)
      client.ingest({ "test" => "payload" }) rescue nil
    end

    it "records a failure on the last retry" do
      cb = client.instance_variable_get(:@circuit_breaker)
      expect(cb).to receive(:record_failure).at_least(:once).and_call_original
      client.ingest({ "test" => "payload" }) rescue nil
    end
  end

  describe "initialize_async circuit isolation" do
    it "does not increment circuit breaker failures when /api/v1/me is unreachable" do
      stub_request(:get, "http://localhost:8080/api/v1/me").to_raise(Errno::ECONNREFUSED)
      isolated_client = described_class.new(config)
      sleep 0.05
      cb = isolated_client.instance_variable_get(:@circuit_breaker)
      expect(cb.failures).to eq(0)
    end
  end
end
