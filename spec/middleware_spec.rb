require "spec_helper"
require "argos"
require "rack/test"

RSpec.describe Argos::Middleware do
  include Rack::Test::Methods

  let(:client) { instance_double(Argos::Client, environment_id: "env1") }
  let(:inner_app) { ->(env) { [200, { "Content-Type" => "text/plain" }, ["OK"]] } }
  let(:app) { described_class.new(inner_app, client: client, mode: :sync) }

  before do
    allow(client).to receive(:check_access).and_return({ blocked: false })
    allow(client).to receive(:is_blocked_verdict?).and_return(false)
    allow(client).to receive(:normalize_verdict).and_return("ALLOW")
  end

  it "skips excluded paths" do
    get "/health"
    expect(last_response.status).to eq(200)
    expect(client).not_to have_received(:check_access)
  end

  it "blocks access if check_access returns blocked" do
    allow(client).to receive(:check_access).and_return({ blocked: true, block_reason: "test block" })
    get "/"
    expect(last_response.status).to eq(403)
    expect(JSON.parse(last_response.body)["reason"]).to eq("test block")
  end

  it "allows request if ingest returns ALLOW" do
    allow(client).to receive(:ingest).and_return({ "signal" => "ALLOW" })
    get "/"
    expect(last_response.status).to eq(200)
    expect(last_response.body).to eq("OK")
  end

  it "blocks request if ingest returns BLOCK" do
    allow(client).to receive(:ingest).and_return({ "signal" => "BLOCK", "decision" => { "reason" => "xss detected" } })
    allow(client).to receive(:is_blocked_verdict?).and_return(true)
    get "/"
    expect(last_response.status).to eq(403)
    expect(JSON.parse(last_response.body)["reason"]).to eq("xss detected")
  end

  it "adds X-Argos-Verdict header to allowed responses in sync mode" do
    allow(client).to receive(:ingest).and_return({ "signal" => "ALLOW" })
    get "/"
    expect(last_response.status).to eq(200)
    expect(last_response.headers["x-argos-verdict"]).to eq("ALLOW")
  end

  context "async mode" do
    let(:app) { described_class.new(inner_app, client: client, mode: :async) }

    it "adds X-Argos-Verdict: allow and X-Argos-Reason: async_pending" do
      allow(client).to receive(:queue_event)
      get "/"
      expect(last_response.status).to eq(200)
      expect(last_response.headers["x-argos-verdict"]).to eq("allow")
      expect(last_response.headers["x-argos-reason"]).to eq("async_pending")
    end
  end

  it "blocked response carries x-argos-verdict: BLOCK" do
    allow(client).to receive(:check_access).and_return({ blocked: true, block_reason: "banned" })
    get "/"
    expect(last_response.status).to eq(403)
    expect(last_response.headers["x-argos-verdict"]).to eq("BLOCK")
  end
end
