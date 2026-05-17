require "spec_helper"
require "argos"

RSpec.describe Argos::Validation::SpecValidator do
  let(:base_url) { "http://argos.test" }
  let(:api_key)  { "test-key" }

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

  def stub_spec_ok(spec = mini_spec)
    stub_request(:get, "#{base_url}/api/v1/spec")
      .to_return(
        status: 200,
        body:   { spec: spec.to_json }.to_json,
        headers: { "Content-Type" => "application/json" }
      )
  end

  subject(:validator) { described_class.new(base_url, api_key) }

  describe "happy path" do
    before do
      stub_spec_ok
      # Use synchronous fetch (don't rely on background Thread)
      validator.send(:fetch_and_load)
    end

    it "loads the spec and reports counts" do
      expect(validator.loaded?).to be true
      expect(validator.path_count).to eq(2)
    end

    it "validates a known route" do
      result = validator.validate(method: "GET", path: "/api/todos")
      expect(result["valid"]).to be true
      expect(result["route_matched"]).to be true
      expect(result["matched_path"]).to eq("/api/todos")
      expect(result["violations"]).to be_empty
    end

    it "matches paths with parameters" do
      result = validator.validate(method: "PATCH", path: "/api/todos/42")
      expect(result["valid"]).to be true
      expect(result["matched_path"]).to eq("/api/todos/{id}")
    end

    it "reports UNKNOWN_ROUTE with severity 80 for unknown paths" do
      result = validator.validate(method: "GET", path: "/no/such/route")
      expect(result["valid"]).to be false
      expect(result["route_matched"]).to be false
      expect(result["violations"].first).to include(
        "type" => "UNKNOWN_ROUTE",
        "severity" => 80
      )
    end

    it "reports UNKNOWN_ROUTE when method not allowed" do
      result = validator.validate(method: "PUT", path: "/api/todos")
      expect(result["valid"]).to be false
      expect(result["route_matched"]).to be true
      expect(result["violations"].first["type"]).to eq("UNKNOWN_ROUTE")
      expect(result["violations"].first["message"]).to include("PUT")
    end

    it "reports INVALID_BODY with severity 50 for malformed JSON" do
      result = validator.validate(
        method: "POST",
        path:   "/api/todos",
        body:   "this is not json"
      )
      expect(result["valid"]).to be false
      expect(result["route_matched"]).to be true
      expect(result["violations"].first).to include(
        "type"     => "INVALID_BODY",
        "severity" => 50
      )
    end
  end

  describe "fail-open behaviour" do
    it "returns nil when spec cannot be loaded" do
      stub_request(:get, "#{base_url}/api/v1/spec").to_return(status: 500)
      result = validator.validate(method: "GET", path: "/api/todos")
      expect(result).to be_nil
    end

    it "swallows network exceptions during initialize_async" do
      stub_request(:get, "#{base_url}/api/v1/spec").to_raise(Errno::ECONNREFUSED)
      thread = validator.initialize_async
      thread.join
      expect(validator.loaded?).to be false
    end
  end

  describe "caching" do
    it "refreshes the spec when the TTL has expired" do
      stub_spec_ok
      v = described_class.new(base_url, api_key, ttl: 0.05)
      v.send(:fetch_and_load)
      v.validate(method: "GET", path: "/api/todos")
      expect(WebMock).to have_requested(:get, "#{base_url}/api/v1/spec").once

      sleep 0.1
      v.validate(method: "GET", path: "/api/todos")
      expect(WebMock).to have_requested(:get, "#{base_url}/api/v1/spec").twice
    end
  end
end
