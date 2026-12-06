# frozen_string_literal: true

require_relative '../../test_helper'
require 'pigeon'
require 'stringio'

describe Pigeon::Response do
  describe 'responses that allow a body' do
    describe 'receiving a response from an IO' do
      it 'reads a Content-Length-framed response from an IO' do
        header = <<~HTTP.gsub("\n", TestHelper::CRLF)
          HTTP/1.1 200 OK
          Content-Type: text/plain
          Content-Length: 5

        HTTP
        body = 'Hello'
        io = StringIO.new(header + body)

        response = Pigeon::Response.read(io)

        assert_equal 'Hello', response.body
      end

      it 'reads the body through EOF when Content-Length is absent' do
        header = <<~HTTP.gsub("\n", TestHelper::CRLF)
          HTTP/1.1 200 OK
          Content-Type: text/plain
          Connection: close

        HTTP
        io = StringIO.new("#{header}Hello")

        response = Pigeon::Response.read(io)

        assert_equal 'Hello', response.body
        assert_nil response.head.content_length
      end

      it 'reads the body through EOF when no headers are present' do
        header = <<~HTTP.gsub("\n", TestHelper::CRLF)
          HTTP/1.1 200 OK

        HTTP
        io = StringIO.new("#{header}Hello")

        response = Pigeon::Response.read(io)

        assert_equal 'Hello', response.body
      end

      it 'reads the body when the reason phrase contains 204' do
        header = <<~HTTP.gsub("\n", TestHelper::CRLF)
          HTTP/1.1 404 Error 204
          Content-Type: text/plain
          Content-Length: 5

        HTTP
        io = StringIO.new("#{header}Hello")

        response = Pigeon::Response.read(io)

        assert_equal 'Hello', response.body
      end

      it 'reads the body when the request method is GET' do
        header = <<~HTTP.gsub("\n", TestHelper::CRLF)
          HTTP/1.1 200 OK
          Content-Type: text/plain
          Content-Length: 5

        HTTP
        body = 'Hello'
        following_data = 'unread data'
        io = StringIO.new(header + body + following_data)

        response = Pigeon::Response.read(io, request_method: 'GET')

        assert_equal 'Hello', response.body
        assert_equal header.bytesize + body.bytesize, io.pos
        assert_equal following_data, io.read
      end
    end

    describe 'parsing a received message' do
      it 'preserves repeated response headers in their received order' do
        raw_response = <<~HTTP.gsub("\n", TestHelper::CRLF)
          HTTP/1.1 200 OK
          X-Note: first
          x-note: second

        HTTP

        response = Pigeon::Response.parse(raw_response)

        assert_equal [%w[x-note first], %w[x-note second]], response.head.headers
      end

      it 'extracts Content-Length as an integer' do
        header = <<~HTTP.gsub("\n", TestHelper::CRLF)
          HTTP/1.1 200 OK
          Content-Type: text/plain
          Content-Length: 5
          Connection: close

        HTTP
        body = 'Hello'
        raw_response = header + body

        response = Pigeon::Response.parse(raw_response)

        assert_equal 5, response.head.content_length
      end

      it 'accepts a response without Content-Type' do
        header = <<~HTTP.gsub("\n", TestHelper::CRLF)
          HTTP/1.1 200 OK
          Content-Length: 5
          Connection: close

        HTTP
        body = 'Hello'
        raw_response = header + body

        response = Pigeon::Response.parse(raw_response)

        assert_nil response.head.content_type
        assert_equal 'Hello', response.body
      end

      it 'does not infer Content-Length from the body when the header is absent' do
        header = <<~HTTP.gsub("\n", TestHelper::CRLF)
          HTTP/1.1 200 OK
          Content-Type: text/plain
          Connection: close

        HTTP
        body = 'Hello'
        raw_response = header + body

        response = Pigeon::Response.parse(raw_response)

        assert_nil response.head.content_length
        assert_equal 'Hello', response.body
      end

      it 'preserves a declared Content-Length of zero' do
        raw_response = <<~HTTP.gsub("\n", TestHelper::CRLF)
          HTTP/1.1 200 OK
          Content-Type: text/plain
          Content-Length: 0
          Connection: close

        HTTP

        response = Pigeon::Response.parse(raw_response)

        assert_equal 0, response.head.content_length
        assert_equal '', response.body
      end

      it 'preserves multiword reason phrases' do
        header = <<~HTTP.gsub("\n", TestHelper::CRLF)
          HTTP/1.1 404 Not Found
          Content-Type: text/plain
          Content-Length: 9
          Connection: close

        HTTP
        body = 'Not Found'
        response = Pigeon::Response.parse(header + body)

        assert_equal 404, response.head.status_code
        assert_equal 'Not Found', response.head.reason_phrase
      end

      it 'preserves CRLF within the body' do
        header = <<~HTTP.gsub("\n", TestHelper::CRLF)
          HTTP/1.1 200 OK
          Content-Type: text/plain
          Content-Length: 12
          Connection: close

        HTTP
        body = "Hello\r\nWorld"
        response = Pigeon::Response.parse(header + body)

        assert_equal "Hello\r\nWorld", response.body
      end

      it 'normalizes the HTTP version when reading a response' do
        header = <<~HTTP.gsub("\n", TestHelper::CRLF)
          HTTP/01.00 200 OK
          Content-Type: text/plain
          Content-Length: 5
          Connection: close

        HTTP
        body = 'Hello'
        raw_response = header + body

        response = Pigeon::Response.parse(raw_response)

        assert_equal Pigeon::HTTPVersion.new(major: 1, minor: 0), response.head.http_version
        assert response.to_http.start_with?("HTTP/1.0 200 OK\r\n")
      end
    end

    describe 'sending a response' do
      it 'streams chunks to an IO and skips empty pieces' do
        io = StringIO.new
        head = Pigeon::Response::Head.new(status_code: 200, reason_phrase: 'OK')
        body = Enumerator.new do |chunks|
          assert_includes io.string, "Transfer-Encoding: chunked\r\n\r\n"
          chunks << 'こんにちは'
          chunks << ''
          assert io.string.end_with?("f\r\nこんにちは\r\n")
          chunks << '!'
        end
        response = Pigeon::Response.new(head:, body:)

        response.write_chunked(io, request_http_version: 'HTTP/1.1', close_connection: false)

        expected = <<~HTTP.gsub("\n", TestHelper::CRLF)
          HTTP/1.1 200 OK
          Transfer-Encoding: chunked

          f
          こんにちは
          1
          !
          0

        HTTP
        assert_equal expected, io.string
      end

      it 'rejects chunked responses to HTTP/1.0 requests before writing' do
        io = StringIO.new
        head = Pigeon::Response::Head.new(status_code: 200, reason_phrase: 'OK')
        response = Pigeon::Response.new(head:, body: ['Hello'])

        assert_raises(ArgumentError) { response.write_chunked(io, request_http_version: 'HTTP/1.0') }
        assert_empty io.string
      end

      it 'sends only the headers for HEAD and 204 responses without consuming the stream' do
        body = Enumerator.new { flunk 'Unexpected body enumeration' }
        [[200, 'OK', 'HEAD'], [204, 'No Content', 'GET']].each do |status_code, reason_phrase, request_method|
          io = StringIO.new
          head = Pigeon::Response::Head.new(status_code:, reason_phrase:)
          response = Pigeon::Response.new(head:, body:)

          response.write_chunked(io, request_http_version: 'HTTP/1.1', request_method:)

          expected = <<~HTTP.gsub("\n", TestHelper::CRLF)
            HTTP/1.1 #{status_code} #{reason_phrase}
            Connection: close

          HTTP
          assert_equal expected, io.string
        end
      end

      it 'includes the body when the request method is GET' do
        header = <<~HTTP.gsub("\n", TestHelper::CRLF)
          HTTP/1.1 200 OK
          Content-Type: text/plain
          Content-Length: 5
          Connection: close

        HTTP
        body = 'Hello'
        expected = header + body
        head = Pigeon::Response::Head.new(
          status_code: 200,
          reason_phrase: 'OK',
          headers: [['content-type', 'text/plain']]
        )
        response = Pigeon::Response.new(head:, body:)

        assert_equal expected, response.to_http(request_method: 'GET')
      end

      it 'serializes the specified HTTP version' do
        header = <<~HTTP.gsub("\n", TestHelper::CRLF)
          HTTP/1.0 200 OK
          Content-Type: text/plain
          Content-Length: 5
          Connection: close

        HTTP
        body = 'Hello'
        expected = header + body

        head = Pigeon::Response::Head.new(
          http_version: 'HTTP/1.0',
          status_code: 200,
          reason_phrase: 'OK',
          headers: [['content-type', 'text/plain']]
        )
        response = Pigeon::Response.new(head:, body: 'Hello')

        assert_equal expected, response.to_http
      end

      it 'serializes without Content-Type' do
        header = <<~HTTP.gsub("\n", TestHelper::CRLF)
          HTTP/1.1 200 OK
          Content-Length: 5
          Connection: close

        HTTP
        body = 'Hello'
        expected = header + body

        head = Pigeon::Response::Head.new(
          http_version: 'HTTP/1.1',
          status_code: 200,
          reason_phrase: 'OK'
        )
        response = Pigeon::Response.new(head:, body: 'Hello')

        assert_equal expected, response.to_http
      end
    end
  end
end
