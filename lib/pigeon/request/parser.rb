# frozen_string_literal: true

module Pigeon
  module Request::Parser
    extend self

    REQUEST_LINE_COMPONENTS = %w[
      Method
      Request-URI
      HTTP-Version
    ].freeze
    TOKEN_PATTERN = /\A[!#$%&'*+\-.^_`|~0-9A-Za-z]+\z/
    HTTP_VERSION_PATTERN = %r{\AHTTP/[0-9]+\.[0-9]+\z}

    def parse_head(raw_request)
      raise Pigeon::ParseError, 'Empty request' if raw_request.empty?

      head, separator, = raw_request.partition(Pigeon::CRLF * 2)
      raise Pigeon::ParseError, 'Missing header terminator' if separator.empty?

      request_line, *header_lines = head.split(Pigeon::CRLF)
      method, target, http_version = parse_request_line(request_line.to_s)
      validate_http_version(http_version)
      headers = parse_headers(header_lines)
      host = fetch_host(headers)

      Request::Head.new(method:, target:, http_version:, host:, headers:)
    end

    private

    def parse_request_line(request_line)
      parts = request_line.split

      unless parts.size == REQUEST_LINE_COMPONENTS.size
        raise Pigeon::ParseError, "Request line must contain #{REQUEST_LINE_COMPONENTS.join(', ')}"
      end

      parts
    end

    def parse_headers(header_lines)
      header_lines.map do |line|
        name, separator, value = line.partition(':')
        if name.empty?
          raise Pigeon::ParseError, 'Header must have a field name'
        elsif separator.empty?
          raise Pigeon::ParseError, 'Header line must contain a colon'
        elsif !TOKEN_PATTERN.match?(name)
          raise Pigeon::ParseError, 'Header field name must be a token'
        end

        [name.downcase, value.strip]
      end
    end

    def fetch_host(headers)
      host_header = headers.find { |name, _value| name == 'host' }

      raise Pigeon::ParseError, 'Header must contain host' unless host_header

      host_header.last
    end

    def validate_http_version(http_version)
      return if HTTP_VERSION_PATTERN.match?(http_version)

      raise Pigeon::ParseError, 'Invalid HTTP version'
    end
  end
end
