require "spec_helper"
require "argos/domain/resilience/circuit_breaker"

RSpec.describe Argos::Core::CircuitBreaker do
  it "starts in closed state" do
    cb = described_class.new(3, 1.0)
    expect(cb.open?).to be false
  end

  it "opens after threshold reached" do
    cb = described_class.new(3, 1.0)
    3.times { cb.record_failure }
    expect(cb.open?).to be true
  end

  it "closes after timeout" do
    cb = described_class.new(2, 0.1)
    2.times { cb.record_failure }
    expect(cb.open?).to be true
    sleep 0.2
    expect(cb.open?).to be false
  end

  it "resets failures on success" do
    cb = described_class.new(3, 1.0)
    2.times { cb.record_failure }
    cb.record_success
    expect(cb.open?).to be false
    cb.record_failure
    expect(cb.open?).to be false
  end
end
