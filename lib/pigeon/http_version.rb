# frozen_string_literal: true

module Pigeon
  class HTTPVersion < Data.define(:major, :minor)
    PATTERN = %r{\AHTTP/(?<major>[0-9]+)\.(?<minor>[0-9]+)\z}

    # Returns nil for malformed version strings so callers can handle them.
    # RFC 2616 §3.1 requires receivers to ignore leading zeros.
    # ref: https://www.rfc-editor.org/rfc/rfc2616.html#section-3.1
    def self.parse(value)
      match = PATTERN.match(value)
      return unless match

      major = match[:major].to_i
      minor = match[:minor].to_i
      new(major:, minor:)
    end

    # Raises ParseError when a version is required.
    def self.parse!(value)
      parse(value) || raise(ParseError, 'Invalid HTTP version')
    end

    # RFC 2616 §3.1 requires senders to omit leading zeros.
    def to_s
      "HTTP/#{major}.#{minor}"
    end

    def http_1?
      major == 1
    end

    def http_1_1?
      http_1? && minor == 1
    end

    def http_1_1_or_later?
      http_1? && minor.positive?
    end
  end
end
