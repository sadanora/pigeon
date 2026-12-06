# frozen_string_literal: true

module Pigeon
  class Request::BodyReader
    CONTENT_LENGTH_PATTERN = /\A[0-9]+\z/

    def initialize(io, headers)
      @io = io
      @headers = headers
    end

    def read
      encodings = header_values('transfer-encoding')
      lengths = header_values('content-length')
      return read_chunked_body(encodings, lengths) unless encodings.empty?
      return '' if lengths.empty?

      read_fixed_length_body(content_length(lengths))
    end

    private

    def header_values(field)
      @headers.filter_map { |name, value| value if name == field }
    end

    def read_chunked_body(encodings, lengths)
      raise Pigeon::ParseError, 'Conflicting Transfer-Encoding and Content-Length' unless lengths.empty?
      unless encodings.size == 1 && encodings.first.casecmp?('chunked')
        raise Pigeon::ParseError, 'Transfer-Encoding is not supported by read'
      end

      ChunkedDecoder.new(@io).read
    end

    def content_length(lengths)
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
