require "json"
require "net/http"
require "uri"

module Argos
  module Validation
    # Fetches the Argos OpenAPI spec from the gateway on demand, caches it
    # for an hour, and validates outbound payloads locally before they hit
    # /api/v1/ingest. Mirrors the Go reference implementation.
    #
    # Designed to fail open: any error during fetch/parse/validate is logged
    # and yields a permissive result rather than raising.
    class SpecValidator
      DEFAULT_TTL = 3600  # 1 hour

      def initialize(base_url, api_key, ttl: DEFAULT_TTL)
        @base_url = base_url.to_s.chomp("/")
        @api_key  = api_key.to_s
        @ttl      = ttl
        @spec     = nil
        @paths    = nil
        @last_fetch = nil
        @mutex    = Mutex.new
      end

      def loaded?
        !@spec.nil?
      end

      def last_fetch
        @last_fetch
      end

      def path_count
        @paths ? @paths.size : 0
      end

      # Eagerly fetch the spec. Safe to call in a background Thread.
      def initialize_async
        Thread.new do
          begin
            fetch_and_load
          rescue Exception => e
            warn "[Argos-SDK] Spec validator will retry/initialize on demand: #{e.message}"
          end
        end
      end

      def validate(method:, path:, headers: {}, query: {}, body: nil)
        ensure_fresh
        return nil unless @spec

        normalized_method = method.to_s.downcase

        matched = nil
        @paths.each do |entry|
          if entry[:regex].match?(path)
            matched = entry
            break
          end
        end

        unless matched
          return {
            "valid" => false,
            "route_matched" => false,
            "violations" => [{
              "type" => "UNKNOWN_ROUTE",
              "message" => "No route matched in spec",
              "severity" => 80
            }]
          }
        end

        operation = matched[:operations][normalized_method]
        unless operation
          return {
            "valid" => false,
            "route_matched" => true,
            "matched_path" => matched[:template],
            "violations" => [{
              "type" => "UNKNOWN_ROUTE",
              "message" => "Method #{method.to_s.upcase} not allowed for #{matched[:template]}",
              "severity" => 80
            }]
          }
        end

        violations = []
        request_body = operation["requestBody"]
        has_json_body = request_body && request_body["content"] &&
          request_body["content"]["application/json"]

        if has_json_body && body && !body.to_s.empty?
          begin
            JSON.parse(body)
          rescue JSON::ParserError => e
            violations << {
              "type" => "INVALID_BODY",
              "message" => "Body is not valid JSON: #{e.message}",
              "severity" => 50
            }
          end
        end

        {
          "valid" => violations.empty?,
          "route_matched" => true,
          "matched_path" => matched[:template],
          "violations" => violations
        }
      rescue => e
        warn "[Argos-SDK] Spec validation error: #{e.message}"
        nil
      end

      private

      def fetch_and_load
        uri = URI.parse("#{@base_url}/api/v1/spec")
        http = Net::HTTP.new(uri.host, uri.port)
        http.use_ssl = (uri.scheme == "https")
        http.open_timeout = 5
        http.read_timeout = 10

        req = Net::HTTP::Get.new(uri.request_uri)
        req["X-API-Key"] = @api_key
        req["Content-Type"] = "application/json"

        res = http.request(req)
        unless res.is_a?(Net::HTTPSuccess)
          raise "failed to fetch spec: status #{res.code}"
        end

        envelope = JSON.parse(res.body.to_s)
        raw = envelope["spec"]
        raise "fetched empty openapi spec" if raw.nil? || raw.to_s.empty?

        spec = raw.is_a?(String) ? JSON.parse(raw) : raw
        paths_hash = spec["paths"] || {}

        @mutex.synchronize do
          @spec  = spec
          @paths = paths_hash.map { |template, item|
            {
              template: template,
              regex:    template_to_regex(template),
              operations: item.is_a?(Hash) ? item : {}
            }
          }
          @last_fetch = Time.now
        end

        warn "[Argos-SDK] OpenAPI spec loaded (#{@paths.size} paths)"
      end

      def ensure_fresh
        stale = @spec.nil? || @last_fetch.nil? || (Time.now - @last_fetch) > @ttl
        return unless stale

        begin
          fetch_and_load
        rescue => e
          warn "[Argos-SDK] Background spec refresh failed: #{e.message}"
          @last_fetch = Time.now - @ttl + 300 # retry in ~5 min
        end
      end

      def template_to_regex(template)
        pattern = template.gsub(/\{[^}]+\}/, '([^/]+)')
        Regexp.new("^#{pattern}$")
      end
    end
  end
end
