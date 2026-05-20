module Argos
  module Domain
    module Resilience
      # Pure retry-delay calculator. No I/O, no sleeping.
      class RetryCalculator
        def initialize(base_delay: 0.5, max_delay: 30.0, multiplier: 2.0)
          @base_delay = base_delay
          @max_delay  = max_delay
          @multiplier = multiplier
        end

        def calculate_delay(attempt)
          raw     = @base_delay * (@multiplier**(attempt - 1))
          capped  = [raw, @max_delay].min
          jitter  = rand(0.0..(capped * 0.1))
          capped + jitter
        end
      end
    end
  end
end
