# frozen_string_literal: true

module Pigeon
  class Response::Reader
    CHUNK_SIZE_PATTERN = /\A[0-9a-fA-F]+\z/

    def initialize(io, request_method:)
      @io = io
      @request_method = request_method
    end

    def read
      head = read_head
      parsed_head = Response::Parser.parse_head(head)
      body = read_body(parsed_head)

      Response.new(head: parsed_head, body:)
    end

    private

    # Reads through the empty line, leaving the body unread.
    #
    #   @io = StringIO.new("HTTP/1.1 200 OK\r\nContent-Length: 5\r\n\r\nHello")
    #   read_head   # => "HTTP/1.1 200 OK\r\nContent-Length: 5\r\n\r\n"
    #   @io.read(5) # => "Hello"
    def read_head
      # `first` stops enumeration once the header group is complete.
      lines = @io.each_line.slice_after { |line| line == Pigeon::CRLF }.first
      head = lines&.join || ''

      raise Pigeon::ParseError, 'Empty response' if head.empty?
      raise Pigeon::ParseError, 'Missing header terminator' unless head.end_with?(Pigeon::CRLF * 2)

      head
    end

    def read_body(parsed_head)
      return '' if parsed_head.bodyless?
      return '' if @request_method == 'HEAD'

      return read_encoded_body(parsed_head) if parsed_head.transfer_encoding?

      content_length = parsed_head.content_length
      return @io.read if content_length.nil?

      body = @io.read(content_length) || ''
      raise Pigeon::ParseError, 'Body is shorter than Content-Length' if body.bytesize < content_length

      body
    end

    def read_encoded_body(parsed_head)
      return read_chunked_body if parsed_head.chunked?

      raise Pigeon::ParseError, 'Transfer-Encoding is not supported by read'
    end

    def read_chunked_body
      body = ''.b
      loop do
        size = read_chunk_size
        break if size.zero?

        read_chunk_data(body, size)
        raise Pigeon::ParseError, 'Missing chunk terminator' unless @io.read(2) == Pigeon::CRLF
      end

      loop do
        break if read_chunk_line == Pigeon::CRLF
      end
      body
    end

    def read_chunk_size
      size, = read_chunk_line.delete_suffix(Pigeon::CRLF).partition(';')
      raise Pigeon::ParseError, 'Invalid chunk size' unless size.match?(CHUNK_SIZE_PATTERN)

      Integer(size, 16)
    end

    def read_chunk_data(body, remaining)
      while remaining.positive?
        data = @io.read([remaining, 16_384].min)
        raise Pigeon::ParseError, 'Incomplete chunk data' if data.nil? || data.empty?

        body << data
        remaining -= data.bytesize
      end
    end

    def read_chunk_line
      line = @io.gets("\n")
      raise Pigeon::ParseError, 'Incomplete chunked body' unless line&.end_with?(Pigeon::CRLF)

      line
    end
  end
end
