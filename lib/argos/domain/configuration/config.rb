module Argos
  # SDK configuration. Pure data — no I/O.
  class Config
    attr_accessor :api_key, :base_url, :environment_id, :timeout,
                  :max_retries, :circuit_breaker_threshold,
                  :circuit_breaker_timeout, :blocklist_cache_ttl,
                  :auto_block_on_block, :queue_size, :flush_interval,
                  :spec_cache_ttl

    def initialize
      @api_key = nil
      @base_url = "https://api.argossecops.com"
      @environment_id = nil
      @timeout = 5.0
      @max_retries = 3
      @circuit_breaker_threshold = 5
      @circuit_breaker_timeout = 60.0
      @blocklist_cache_ttl = 60.0
      @auto_block_on_block = true
      @queue_size = 1000
      @flush_interval = 5.0
      @spec_cache_ttl = 3600.0
    end
  end
end
