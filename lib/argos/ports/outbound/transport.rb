module Argos
  module Ports
    module Outbound
      TransportRequest = Struct.new(:method, :endpoint, :body, :query, :extra_headers, keyword_init: true) do
        def initialize(method:, endpoint:, body: nil, query: nil, extra_headers: {})
          super
        end
      end

      TransportResponse = Struct.new(:status, :body, :retry_after_secs, keyword_init: true) do
        def initialize(status:, body:, retry_after_secs: nil)
          super
        end

        def success?
          status >= 200 && status < 300
        end
      end

      # Outbound transport port: how the application layer talks to the
      # Argos gateway. Default adapter is `Argos::Adapters::Http::NetHttpTransport`.
      class Transport
        def send(request)
          raise NotImplementedError
        end
      end
    end
  end
end
