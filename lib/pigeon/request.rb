# frozen_string_literal: true

module Pigeon
  class Request
    attr_reader :method, :target, :http_version, :host, :body

    REQUEST_LINE_COMPONENTS = %w[
      Method
      Request-URI
      HTTP-Version
    ].freeze
    TOKEN_PATTERN = /\A[!#$%&'*+\-.^_`|~0-9A-Za-z]+\z/
    HTTP_VERSION_PATTERN = %r{\AHTTP/[0-9]+\.[0-9]+\z}
    CONTENT_LENGTH_PATTERN = /\A[0-9]+\z/

    def self.read(io)
      lines = io.each_line("\n").slice_after { |line| line == Pigeon::CRLF }.first
      head, = split_message(lines&.join || '')
      attributes, headers = parse_head(head)
      body = read_body(io, content_length(headers))
      new(**attributes, body:)
    end

    def self.parse(raw_request)
      head, = split_message(raw_request)
      attributes, = parse_head(head)
      new(**attributes)
    end

    def self.parse_head(head)
      request_line, *header_lines = head.split(Pigeon::CRLF)
      method, target, http_version = parse_request_line(request_line.to_s)
      validate_http_version(http_version)
      headers = parse_headers(header_lines)
      host = fetch_host(headers)

      [{ method:, target:, http_version:, host: }, headers]
    end
    private_class_method :parse_head

    def self.content_length(headers)
      if headers.any? { |name, _| name == 'transfer-encoding' }
        raise Pigeon::ParseError, 'Transfer-Encoding is not supported by read'
      end

      lengths = headers.filter { |header| header.first == 'content-length' }
      return 0 if lengths.empty?

      value = lengths.first.last
      raise ParseError, 'Invalid Content-Length' unless lengths.size == 1 && value.match?(CONTENT_LENGTH_PATTERN)

      Integer(value, 10)
    end
    private_class_method :content_length

    def self.read_body(io, length)
      body = io.read(length) || ''
      raise Pigeon::ParseError, 'Body is shorter than Content-Length' if body.bytesize < length

      body
    end
    private_class_method :read_body

    def self.split_message(raw_request)
      raise Pigeon::ParseError, 'Empty request' if raw_request.empty?

      head, separator, body = raw_request.partition(Pigeon::CRLF * 2)

      raise Pigeon::ParseError, 'Missing header terminator' if separator.empty?

      [head, body]
    end
    private_class_method :split_message

    def self.parse_request_line(request_line)
      parts = request_line.split

      unless parts.size == REQUEST_LINE_COMPONENTS.size
        raise Pigeon::ParseError, "Request line must contain #{REQUEST_LINE_COMPONENTS.join(', ')}"
      end

      parts
    end
    private_class_method :parse_request_line

    def self.parse_headers(header_lines)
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
    private_class_method :parse_headers

    def self.fetch_host(headers)
      host_header = headers.find { |name, _value| name == 'host' }

      raise Pigeon::ParseError, 'Header must contain host' unless host_header

      host_header.last
    end
    private_class_method :fetch_host

    def self.validate_http_version(http_version)
      return if HTTP_VERSION_PATTERN.match?(http_version)

      raise Pigeon::ParseError, 'Invalid HTTP version'
    end
    private_class_method :validate_http_version

    def initialize(method:, target:, http_version: 'HTTP/1.1', host:, body: '')
      @method = method
      @target = target
      @http_version = http_version
      @host = host
      @body = body
    end

    # RFC 2616 §§4.1 and 5.1 define the message and request-line formats.
    def to_http
      <<~HTTP.gsub("\n", Pigeon::CRLF)
        #{@method} #{@target} #{@http_version}
        Host: #{@host}
        Connection: close

      HTTP
    end
  end
end
