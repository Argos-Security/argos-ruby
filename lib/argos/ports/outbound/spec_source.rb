module Argos
  module Ports
    module Outbound
      # Outbound port: where the SDK obtains the OpenAPI document.
      # Returns the raw JSON string, or `nil` if unavailable.
      class SpecSource
        def fetch
          raise NotImplementedError
        end
      end
    end
  end
end
