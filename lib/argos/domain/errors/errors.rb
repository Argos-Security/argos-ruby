module Argos
  class Error < StandardError; end

  class HttpError < Error
    attr_reader :status, :body
    def initialize(msg, status = nil, body = nil)
      super(msg)
      @status = status
      @body = body
    end
  end

  class AuthenticationError < HttpError; end

  class RateLimitError < HttpError
    attr_reader :retry_after
    def initialize(msg, status = 429, body = nil, retry_after = 60.0)
      super(msg, status, body)
      @retry_after = retry_after
    end
  end

  class ServerError      < HttpError; end
  class CircuitOpenError < Error;     end
  class TimeoutError     < Error;     end
  class ValidationError  < Error;     end
end
