module Argos
  module Ports
    module Outbound
      # Outbound port for diagnostics. Host apps may swap any logger.
      class Diagnostics
        def info(message);  end
        def warn(message);  end
        def error(message); end
      end

      # Default — `warn`/`Kernel#warn` to stderr, matching the SDK's
      # historical behaviour.
      class StderrDiagnostics < Diagnostics
        def info(m);  Kernel.warn("[Argos-SDK] #{m}"); end
        def warn(m);  Kernel.warn("[Argos-SDK] #{m}"); end
        def error(m); Kernel.warn("[Argos-SDK] #{m}"); end
      end

      # No-op — useful in tests.
      class NullDiagnostics < Diagnostics
      end
    end
  end
end
