module Argos
  module Domain
    module Events
      # Pure transformation: fills env_id, client_ip, externalID,
      # userAgent in the metadata hash.
      module EventNormalizer
        def self.normalize(payload, metadata, environment_id)
          m = (metadata || {}).dup

          m["env_id"] = environment_id if !m.key?("env_id") && environment_id

          unless m.key?("client_ip")
            if m["ipAddress"]
              m["client_ip"] = m["ipAddress"]
            elsif payload.is_a?(Hash) && payload["ip_address"]
              m["client_ip"] = payload["ip_address"]
            elsif payload.is_a?(Hash) && payload["actor"].is_a?(Hash) && payload["actor"]["ip"]
              m["client_ip"] = payload["actor"]["ip"]
            end
          end

          if !m.key?("externalID") && !m.key?("external_id")
            user_id = "anonymous"
            if payload.is_a?(Hash) && payload["user_id"]
              user_id = payload["user_id"]
            elsif payload.is_a?(Hash) && payload["actor"].is_a?(Hash) && payload["actor"]["user_id"]
              user_id = payload["actor"]["user_id"]
            end
            m["externalID"] = user_id
          end

          m
        end
      end
    end
  end
end
