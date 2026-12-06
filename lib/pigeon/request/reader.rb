# frozen_string_literal: true

module Pigeon
  class Request::Reader
    CONTENT_LENGTH_PATTERN = /\A[0-9]+\z/

    def initialize(io, request_class: Request)
      @io = io
      @request_class = request_class
    end

    def read_head
      return @head if @head

      lines = @io.each_line("\n").slice_after { |line| line == Pigeon::CRLF }.first
      head = Request::Parser.parse_head(lines&.join || '')
      unless HTTPVersion.http_1?(head.http_version)
        raise UnsupportedHttpVersion, "Unsupported HTTP version: #{head.http_version}"
      end

      @body_length = body_length(head)
      @expects_continue = head.expects_continue?
      @head = head
    end

    def expects_continue?
      read_head
      @expects_continue && @body_length != 0
    end

    def read
      return @request if @request

      head = read_head
      @request = @request_class.new(head:, body: read_body)
    end

    private

    def body_length(head)
      encodings = head.header_values('transfer-encoding')
      lengths = head.header_values('content-length')
      return content_length(lengths) if encodings.empty?

      validate_transfer_encoding(encodings, lengths)
      nil
    end

    def read_body
      return ChunkedDecoder.new(@io).read if @body_length.nil?
      return '' if @body_length.zero?

      read_fixed_length_body(@body_length)
    end

    def validate_transfer_encoding(encodings, lengths)
      raise Pigeon::ParseError, 'Conflicting Transfer-Encoding and Content-Length' unless lengths.empty?
      return if encodings.size == 1 && encodings.first.casecmp?('chunked')

      raise Pigeon::ParseError, 'Transfer-Encoding is not supported by read'
    end

    def content_length(lengths)
      return 0 if lengths.empty?

      value = lengths.first
      raise ParseError, 'Invalid Content-Length' unless lengths.size == 1 && value.match?(CONTENT_LENGTH_PATTERN)

      Integer(value, 10)
    end

    def read_fixed_length_body(length)
      body = @io.read(length) || ''
      raise Pigeon::ParseError, 'Body is shorter than Content-Length' if body.bytesize < length

      body
    end
  end
end
