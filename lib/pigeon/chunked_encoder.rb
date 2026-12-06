# frozen_string_literal: true

module Pigeon
  class ChunkedEncoder
    def initialize(io)
      @io = io
    end

    def write(chunks)
      chunks.each do |chunk|
        next if chunk.empty?

        @io.write(chunk.bytesize.to_s(16), Pigeon::CRLF, chunk, Pigeon::CRLF)
      end
      @io.write('0', Pigeon::CRLF * 2)
      nil
    end
  end
end
