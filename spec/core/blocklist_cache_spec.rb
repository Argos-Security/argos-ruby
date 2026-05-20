require "spec_helper"
require "argos/domain/caching/blocklist_cache"

RSpec.describe Argos::Core::BlocklistCache do
  it "returns nil if key is not found" do
    cache = described_class.new
    expect(cache.get("unknown")).to be_nil
  end

  it "returns blocked status and reason if found" do
    cache = described_class.new
    cache.set("ip:127.0.0.1", true, "bad ip")
    expect(cache.get("ip:127.0.0.1")).to eq([true, "bad ip"])
  end

  it "expires entries according to TTL" do
    cache = described_class.new(ttl: 0.1)
    cache.set("ip:127.0.0.1", true, "bad ip")
    sleep 0.2
    expect(cache.get("ip:127.0.0.1")).to be_nil
  end
end
