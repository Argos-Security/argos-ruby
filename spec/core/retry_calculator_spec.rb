require "spec_helper"
require "argos/domain/resilience/retry_calculator"

RSpec.describe Argos::Core::RetryCalculator do
  it "increases delay with attempts" do
    rc = described_class.new(base_delay: 0.5, max_delay: 30.0, multiplier: 2.0)
    d1 = rc.calculate_delay(1)
    d2 = rc.calculate_delay(2)
    d3 = rc.calculate_delay(3)
    
    expect(d2).to be > d1
    expect(d3).to be > d2
  end

  it "caps at max_delay plus jitter" do
    rc = described_class.new(base_delay: 0.5, max_delay: 30.0, multiplier: 2.0)
    delay = rc.calculate_delay(10)
    expect(delay).to be <= 33.0 # max 30 + 10% jitter
  end
end
