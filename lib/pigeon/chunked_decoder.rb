# frozen_string_literal: true

module Pigeon
  class ChunkedDecoder
    CHUNK_SIZE_PATTERN = /\A[0-9a-fA-F]+\z/

    def initialize(io)
      @io = io
    end

    def read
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

    private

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
