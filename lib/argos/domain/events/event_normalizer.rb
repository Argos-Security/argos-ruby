require "time"

module Argos
  module Domain
    module Events
      # Pure transformation from caller input to the strict v2 event shape
      # parsed by `services/ingestion/internal/domain/event.go`.
      #
      # The parser requires `event.type`, `event.method`, `event.path` and
      # `actor.ip`. A flat convenience event (`event_type`, `user_id`, `ip`)
      # is normalised; a malformed structured event is rejected locally with
      # a ValidationError naming the missing field.
      module EventNormalizer
        CONSUMED_FLAT_KEYS = %w[
          event_type eventType type method http_method path url timestamp
          ip client_ip ip_address user_id userId user user_agent userAgent ua
          session_id sessionId body data
        ].freeze

        # Fills env_id, client_ip, externalID and userAgent in metadata.
        def self.normalize(payload, metadata, environment_id)
          m = (metadata || {}).dup

          m["env_id"] = environment_id if !m.key?("env_id") && environment_id

          unless m.key?("client_ip")
            m["client_ip"] = m["ipAddress"] ||
                             (payload.is_a?(Hash) && (payload["ip_address"] || payload["client_ip"] || payload["ip"])) ||
                             (payload.is_a?(Hash) && payload["actor"].is_a?(Hash) && payload["actor"]["ip"])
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

        # Returns the strict v2 payload. Raises ValidationError when required
        # fields cannot be derived.
        def self.normalize_payload(payload, metadata = nil)
          return {} unless payload.is_a?(Hash)

          p = payload.transform_keys(&:to_s)
          if p["event"].is_a?(Hash)
            from_structured(p, metadata)
          else
            from_flat(p, metadata)
          end
        end

        def self.from_structured(payload, metadata)
          event = payload["event"].transform_keys(&:to_s)
          event["type"]   = required!(event, "type", "event.type")
          event["method"] = required!(event, "method", "event.method")
          event["path"]   = required!(event, "path", "event.path")
          event["timestamp"] ||= Time.now.utc.iso8601

          actor = payload["actor"].is_a?(Hash) ? payload["actor"].transform_keys(&:to_s) : {}
          ip = first_non_empty(actor["ip"], payload["ip"], payload["client_ip"],
                               metadata && metadata["client_ip"])
          raise ValidationError, "missing required field: actor.ip" unless ip

          actor["ip"] = ip
          data = payload["data"].is_a?(Hash) ? payload["data"] : {}
          perf = payload["performance"].is_a?(Hash) ? payload["performance"] : {}

          {
            "schema_version" => payload["schema_version"] || 2,
            "event"          => event,
            "actor"          => actor,
            "data"           => data,
            "performance"    => perf,
          }
        end

        def self.from_flat(payload, metadata)
          type = first_non_empty(payload["event_type"], payload["eventType"], payload["type"])
          unless type
            raise ValidationError,
                  "missing required field: event.type " \
                  "(supply event_type, or send a structured payload with event.type)"
          end

          method  = first_non_empty(payload["method"], payload["http_method"]) || "POST"
          path    = first_non_empty(payload["path"], payload["url"]) || "/"
          ip      = first_non_empty(payload["ip"], payload["client_ip"],
                                    payload["ip_address"], metadata && metadata["client_ip"]) || "0.0.0.0"
          user_id = first_non_empty(payload["user_id"], payload["userId"], payload["user"]) || "anonymous"
          ua      = first_non_empty(payload["user_agent"], payload["userAgent"], payload["ua"]) || ""
          session = first_non_empty(payload["session_id"], payload["sessionId"])

          data = payload["data"].is_a?(Hash) ? payload["data"].dup : {}
          data["body"] = payload["body"] if payload["body"].is_a?(String)
          extras = payload.reject { |k, _| CONSUMED_FLAT_KEYS.include?(k) || k == "schema_version" }
          data["fields"] = extras unless extras.empty?

          actor = { "ip" => ip, "user_id" => user_id, "ua" => ua }
          actor["session_id"] = session if session

          {
            "schema_version" => payload["schema_version"] || 2,
            "event" => {
              "type"      => type,
              "method"    => method,
              "path"      => path,
              "timestamp" => first_non_empty(payload["timestamp"]) || Time.now.utc.iso8601,
            },
            "actor"       => actor,
            "data"        => data,
            "performance" => {},
          }
        end

        def self.required!(hash, key, label)
          value = hash[key]
          if value.nil? || value.to_s.strip.empty?
            raise ValidationError, "missing required field: #{label}"
          end
          value.to_s
        end

        def self.first_non_empty(*values)
          values.each do |v|
            return v.to_s if v && !v.to_s.strip.empty?
          end
          nil
        end
      end
    end
  end
end
