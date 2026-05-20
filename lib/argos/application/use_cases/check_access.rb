module Argos
  module Application
    module UseCases
      class CheckAccess
        def initialize(transport:, cache:, breaker:)
          @transport = transport
          @cache     = cache
          @breaker   = breaker
        end

        def is_ip_blocked(ip)
          query("ip:#{ip}", "/api/v1/admin/blocklist/ip/check", "ip" => ip)
        end

        def is_user_blocked(user_id)
          query("user:#{user_id}", "/api/v1/admin/blocklist/user/check", "user_id" => user_id)
        end

        def check_access(ip: nil, user_id: nil)
          status = {
            blocked: false, block_reason: nil,
            ip_blocked: false, ip_reason: nil,
            user_blocked: false, user_reason: nil,
          }
          if ip
            blocked, reason = is_ip_blocked(ip)
            if blocked
              status[:ip_blocked] = true; status[:ip_reason] = reason
              status[:blocked]    = true; status[:block_reason] = reason
            end
          end
          if user_id
            blocked, reason = is_user_blocked(user_id)
            if blocked
              status[:user_blocked] = true; status[:user_reason] = reason
              status[:blocked]      = true
              status[:block_reason] = status[:block_reason] ? "#{status[:block_reason]}; #{reason}" : reason
            end
          end
          status
        end

        private

        def query(cache_key, endpoint, params)
          cached = @cache.get(cache_key)
          return cached if cached
          return [false, nil] if @breaker.open?
          begin
            res  = @transport.send(Ports::Outbound::TransportRequest.new(
              method: :get, endpoint: endpoint, query: params,
            ))
            data = Services::ResponseInterpreter.interpret(res)
            blocked = data["blocked"] || false
            reason  = data["reason"]
            @cache.set(cache_key, blocked, reason)
            [blocked, reason]
          rescue
            [false, nil]
          end
        end
      end
    end
  end
end
