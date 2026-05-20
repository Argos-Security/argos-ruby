module Argos
  module Domain
    module Resilience
      # Pure state machine: counts consecutive failures, opens after
      # `threshold` hits, auto-resets after `timeout`.
      class CircuitBreaker
        attr_reader :failures, :state, :last_failure_time, :threshold, :timeout

        def initialize(threshold, timeout)
          @threshold         = threshold
          @timeout           = timeout
          @failures          = 0
          @state             = :closed
          @last_failure_time = nil
          @mutex             = Mutex.new
        end

        def open?
          @mutex.synchronize do
            if @state == :open
              if Time.now.to_f - @last_failure_time > @timeout
                @state = :half_open
                return false
              end
              return true
            end
            false
          end
        end

        def record_success
          @mutex.synchronize do
            @failures = 0
            @state    = :closed
          end
        end

        def record_failure
          @mutex.synchronize do
            @failures += 1
            if @failures >= @threshold
              @state             = :open
              @last_failure_time = Time.now.to_f
            end
          end
        end
      end
    end
  end
end
