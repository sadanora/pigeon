# frozen_string_literal: true

require_relative '../../test_helper'
require 'pigeon'
require 'stringio'

describe Pigeon::Response do
  describe 'reading a chunked response' do
    let(:header) do
      <<~HTTP.gsub("\n", TestHelper::CRLF)
        HTTP/1.1 200 OK
        Transfer-Encoding: Chunked
        Content-Length: 1

      HTTP
    end

    it 'decodes multiple chunks and leaves the next response unread after trailers' do
      chunks = <<~HTTP.gsub("\n", TestHelper::CRLF)
        F;note=example
        こんにちは
        1
        !
        0
        X-Note: done

      HTTP
      next_response = <<~HTTP.gsub("\n", TestHelper::CRLF)
        HTTP/1.1 204 No Content

      HTTP
      io = StringIO.new(header + chunks + next_response)

      assert_equal 'こんにちは!'.b, Pigeon::Response.read(io).body
      assert_equal next_response, io.read
    end

    it 'reads a zero-length body' do
      io = StringIO.new("#{header}0\r\n\r\n")

      assert_equal '', Pigeon::Response.read(io).body
    end

    {
      'an invalid chunk size' => ["Z\r\n", 'Invalid chunk size'],
      'truncated chunk data' => ["5\r\nHey", 'Incomplete chunk data'],
      'a missing chunk terminator' => ["3\r\nHey\r", 'Missing chunk terminator'],
      'a missing final empty line' => ["0\r\nX-Note: done\r\n", 'Incomplete chunked body']
    }.each do |description, (chunks, message)|
      it "rejects #{description}" do
        error = assert_raises(Pigeon::ParseError) { Pigeon::Response.read(StringIO.new(header + chunks)) }

        assert_equal message, error.message
      end
    end
  end
end
