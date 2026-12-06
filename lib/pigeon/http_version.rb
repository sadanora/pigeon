# frozen_string_literal: true

module Pigeon
  module HTTPVersion
    HTTP_1_1 = 'HTTP/1.1'
    PATTERN = %r{\AHTTP/(?<major>[0-9]+)\.(?<minor>[0-9]+)\z}

    def self.valid?(value)
      PATTERN.match?(value)
    end

    def self.http_1?(value)
      match = PATTERN.match(value)
      return false unless match

      major_version = match[:major].to_i
      major_version == 1
    end

    def self.http_1_1_or_later?(value)
      match = PATTERN.match(value)
      return false unless match

      major_version = match[:major].to_i
      minor_version = match[:minor].to_i
      major_version == 1 && minor_version.positive?
    end

    def self.allows_chunked_response?(request_version:, response_version:)
      response_version == HTTP_1_1 && http_1_1_or_later?(request_version)
    end
  end
end
