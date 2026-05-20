require "json"

module Argos
  module Domain
    module Validation
      # Parsed, ready-to-use OpenAPI document. Built once via [[parse]]
      # from the raw envelope returned by the gateway.
      class OpenApiSpec
        # @!attribute paths
        #   @return [Array<Hash>] each entry is `{template:, regex:, operations:}`
        attr_reader :paths, :raw

        def initialize(raw, paths)
          @raw   = raw
          @paths = paths
        end

        def self.parse(raw_string)
          return nil if raw_string.nil? || raw_string.to_s.strip.empty?

          begin
            doc = JSON.parse(raw_string)
          rescue JSON::ParserError, TypeError
            return nil
          end
          return nil unless doc.is_a?(Hash)

          paths_hash = doc["paths"] || {}
          paths = paths_hash.map do |template, item|
            {
              template:   template,
              regex:      template_to_regex(template),
              operations: item.is_a?(Hash) ? item.transform_keys(&:downcase) : {},
            }
          end
          new(doc, paths)
        end

        def self.template_to_regex(template)
          Regexp.new("^#{template.gsub(/\{[^}]+\}/, '([^/]+)')}$")
        end
      end
    end
  end
end
