require "spec_helper"
require "argos"
require "json"

# Targets `Argos::Application::Services::SpecValidationService` directly
# through its outbound ports — no WebMock, no real HTTP.

RSpec.describe Argos::Application::Services::SpecValidationService do
  let(:mini_spec) do
    {
      "openapi" => "3.0.0",
      "paths" => {
        "/api/todos" => {
          "get"  => { "summary" => "list" },
          "post" => {
            "summary" => "create",
            "requestBody" => {
              "content" => { "application/json" => { "schema" => {} } }
            }
          }
        },
        "/api/todos/{id}" => {
          "patch"  => { "summary" => "update" },
          "delete" => { "summary" => "destroy" }
        }
      }
    }
  end

  # ─── Stub ports ────────────────────────────────────────────────────────
  class StubSpecSource < Argos::Ports::Outbound::SpecSource
    attr_reader :call_count
    def initialize(response)
      @response = response
      @call_count = 0
    end
    def fetch
      @call_count += 1
      @response
    end
  end

  class StubClock < Argos::Ports::Outbound::Clock
    def initialize(start = 1_000_000.0)
      @now = start
    end
    def now; @now end
    def advance(s); @now += s end
  end

  def make(return_spec: true, ttl: 3600.0)
    src   = StubSpecSource.new(return_spec ? mini_spec.to_json : nil)
    clock = StubClock.new
    svc   = described_class.new(
      source: src,
      ttl: ttl,
      clock: clock,
      diagnostics: Argos::Ports::Outbound::NullDiagnostics.new,
    )
    [svc, src, clock]
  end

  describe "happy path" do
    it "loads the spec and reports counts" do
      svc, _, _ = make
      svc.send(:fetch_and_load)
      expect(svc.loaded?).to be true
      expect(svc.path_count).to eq(2)
    end

    it "validates a known route" do
      svc, _, _ = make
      svc.send(:fetch_and_load)
      result = svc.validate(method: "GET", path: "/api/todos")
      expect(result["valid"]).to be true
      expect(result["route_matched"]).to be true
      expect(result["matched_path"]).to eq("/api/todos")
      expect(result["violations"]).to be_empty
    end

    it "matches paths with parameters" do
      svc, _, _ = make
      svc.send(:fetch_and_load)
      result = svc.validate(method: "PATCH", path: "/api/todos/42")
      expect(result["valid"]).to be true
      expect(result["matched_path"]).to eq("/api/todos/{id}")
    end

    it "reports UNKNOWN_ROUTE with severity 80 for unknown paths" do
      svc, _, _ = make
      svc.send(:fetch_and_load)
      result = svc.validate(method: "GET", path: "/no/such/route")
      expect(result["valid"]).to be false
      expect(result["route_matched"]).to be false
      expect(result["violations"].first).to include(
        "type" => "UNKNOWN_ROUTE",
        "severity" => 80,
      )
    end

    it "reports UNKNOWN_ROUTE when method not allowed" do
      svc, _, _ = make
      svc.send(:fetch_and_load)
      result = svc.validate(method: "PUT", path: "/api/todos")
      expect(result["valid"]).to be false
      expect(result["route_matched"]).to be true
      expect(result["violations"].first["type"]).to eq("UNKNOWN_ROUTE")
      expect(result["violations"].first["message"]).to include("PUT")
    end

    it "reports INVALID_BODY with severity 50 for malformed JSON" do
      svc, _, _ = make
      svc.send(:fetch_and_load)
      result = svc.validate(method: "POST", path: "/api/todos", body: "this is not json")
      expect(result["valid"]).to be false
      expect(result["route_matched"]).to be true
      expect(result["violations"].first).to include(
        "type" => "INVALID_BODY",
        "severity" => 50,
      )
    end
  end

  describe "fail-open behaviour" do
    it "returns nil when spec cannot be loaded" do
      svc, _, _ = make(return_spec: false)
      result = svc.validate(method: "GET", path: "/api/todos")
      expect(result).to be_nil
    end

    it "swallows exceptions during initialize_async" do
      bad_source = Class.new(Argos::Ports::Outbound::SpecSource) do
        def fetch; raise StandardError, "network error" end
      end.new
      svc = described_class.new(
        source: bad_source, ttl: 3600.0,
        clock: StubClock.new,
        diagnostics: Argos::Ports::Outbound::NullDiagnostics.new,
      )
      thread = svc.initialize_async
      thread.join
      expect(svc.loaded?).to be false
    end
  end

  describe "caching" do
    it "refreshes the spec when the TTL has expired" do
      svc, src, clock = make(ttl: 30.0)
      svc.send(:fetch_and_load)
      expect(src.call_count).to eq(1)

      svc.validate(method: "GET", path: "/api/todos")
      expect(src.call_count).to eq(1) # still cached

      clock.advance(60.0)  # jump past TTL
      svc.validate(method: "GET", path: "/api/todos")
      expect(src.call_count).to eq(2) # refreshed
    end
  end
end
