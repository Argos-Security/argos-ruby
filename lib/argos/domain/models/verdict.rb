module Argos
  # Normalized verdict constants.
  module Verdict
    ALLOW   = "ALLOW".freeze
    BLOCK   = "BLOCK".freeze
    PENDING = "PENDING".freeze
    FLAG    = "FLAG".freeze

    # Returns the upper-cased verdict from an event hash. Checks (in order):
    # signal → verdict → Verdict → decision.verdict.
    def self.normalize(event)
      return "" unless event.is_a?(Hash)
      raw = event["signal"] ||
            event["verdict"] ||
            event["Verdict"] ||
            (event["decision"].is_a?(Hash) ? event["decision"]["verdict"] : nil)
      raw.to_s.upcase
    end

    def self.block?(raw)
      raw.to_s.upcase == BLOCK
    end
  end
end
