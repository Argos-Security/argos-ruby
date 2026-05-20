module Argos
  module Domain
    module Caching
      # In-memory TTL cache of blocklist lookups.
      class BlocklistCache
        def initialize(ttl: 60.0)
          @ttl   = ttl
          @cache = {}
          @mutex = Mutex.new
        end

        def get(key)
          @mutex.synchronize do
            entry = @cache[key]
            if entry && Time.now.to_f < entry[:expires_at]
              return [entry[:blocked], entry[:reason]]
            end
            nil
          end
        end

        def set(key, blocked, reason)
          @mutex.synchronize do
            @cache[key] = {
              blocked:    blocked,
              reason:     reason,
              expires_at: Time.now.to_f + @ttl,
            }
          end
        end
      end
    end
  end
end
