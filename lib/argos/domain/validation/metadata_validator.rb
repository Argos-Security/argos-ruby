require "ipaddr"
require "json"

module Argos
  module Domain
    module Validation
      # Validates outbound metadata before it hits `/api/v1/ingest`.
      module MetadataValidator
        UUID_PATTERN    = /\A[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}\z/.freeze
        RFC3339_PATTERN = /\A\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(\.\d+)?(Z|[+-]\d{2}:\d{2})\z/.freeze

        def self.validate!(metadata)
          errors = []

          ext_id = metadata["externalID"] || metadata["external_id"]
          if ext_id.nil? || ext_id.to_s.empty?
            errors << { field: "externalID", message: "cannot be empty" }
          elsif ext_id.to_s.length > 512
            errors << { field: "externalID", message: "exceeds maximum length of 512" }
          end

          env_id = metadata["env_id"] || metadata["environment_id"]
          if env_id && !env_id.to_s.empty? && !env_id.to_s.match?(UUID_PATTERN)
            errors << { field: "env_id", message: "must be a valid UUID" }
          end

          client_ip = metadata["client_ip"] || metadata["ipAddress"]
          if client_ip && !client_ip.to_s.empty?
            begin
              IPAddr.new(client_ip.to_s)
            rescue IPAddr::InvalidAddressError, IPAddr::AddressFamilyError
              errors << { field: "client_ip", message: "invalid IP address format" }
            end
          end

          timestamp = metadata["timestamp"] || metadata["time"]
          if timestamp && !timestamp.to_s.empty? && !timestamp.to_s.match?(RFC3339_PATTERN)
            errors << { field: "timestamp", message: "must be a valid RFC3339 datetime" }
          end

          ua = metadata["userAgent"] || metadata["user_agent"]
          if ua && ua.to_s.length > 1024
            errors << { field: "userAgent", message: "exceeds maximum length of 1024" }
          end

          sid = metadata["sessionID"] || metadata["session_id"]
          if sid && sid.to_s.length > 256
            errors << { field: "sessionID", message: "exceeds maximum length of 256" }
          end

          raise ValidationError, "Metadata validation failed: #{errors.to_json}" unless errors.empty?
        end
      end
    end
  end
end
