module Argos
  module Ports
    module Outbound
      # Outbound port for time. Tests can substitute a frozen clock.
      class Clock
        def now
          Time.now.to_f
        end
      end

      SystemClock = Clock
    end
  end
end
