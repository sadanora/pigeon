# frozen_string_literal: true

require_relative '../../test_helper'
require 'pigeon'
require 'stringio'

describe Pigeon::Response::Reader do
  let(:crlf) { "\r\n" }

  describe '#read' do
    it 'stops reading after the declared number of body bytes' do
      header = <<~HTTP.gsub("\n", crlf)
        HTTP/1.1 200 OK
        Content-Type: text/plain
        Content-Length: 15

      HTTP
      body = 'こんにちわ'
      following_data = 'unread data'
      io = StringIO.new(header + body + following_data)

      response = Pigeon::Response::Reader.new(io, request_method: 'GET').read

      assert_equal 'こんにちわ'.bytes, response.body.bytes
      assert_equal header.bytesize + body.bytesize, io.pos
      assert_equal 'unread data', io.read
    end

    it 'rejects a body shorter than the declared Content-Length' do
      header = <<~HTTP.gsub("\n", crlf)
        HTTP/1.1 200 OK
        Content-Type: text/plain
        Content-Length: 6

      HTTP
      io = StringIO.new("#{header}Hello")

      error = assert_raises(Pigeon::ParseError) do
        Pigeon::Response::Reader.new(io, request_method: 'GET').read
      end

      assert_equal 'Body is shorter than Content-Length', error.message
    end
  end
end
