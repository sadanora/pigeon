# frozen_string_literal: true

require_relative 'test_helper'
require 'pigeon'
require 'stringio'

describe Pigeon::Request do
  describe '#to_http' do
    it 'serializes a GET request' do
      request = Pigeon::Request.new(
        method: 'GET',
        target: '/',
        host: 'localhost:8080'
      )

      expected = <<~HTTP.gsub("\n", TestHelper::CRLF)
        GET / HTTP/1.1
        Host: localhost:8080
        Connection: close

      HTTP

      assert_equal expected, request.to_http
    end

    it 'preserves the HTTP version' do
      request = Pigeon::Request.new(
        method: 'GET',
        target: '/',
        http_version: 'HTTP/1.0',
        host: 'localhost:8080'
      )

      expected = <<~HTTP.gsub("\n", TestHelper::CRLF)
        GET / HTTP/1.0
        Host: localhost:8080
        Connection: close

      HTTP

      assert_equal expected, request.to_http
    end
  end

  describe '.read_head' do
    it 'rejects unsupported major versions before reading the body' do
      header = <<~HTTP.gsub("\n", TestHelper::CRLF)
        POST / HTTP/99.42
        Host: localhost:8080
        Content-Length: 5

      HTTP
      io = StringIO.new("#{header}Hello")

      assert_raises(Pigeon::UnsupportedHttpVersion) { Pigeon::Request.read_head(io) }
      assert_equal 'Hello', io.read
    end

    it 'accepts HTTP/1.0 requests' do
      header = <<~HTTP.gsub("\n", TestHelper::CRLF)
        GET / HTTP/1.0
        Host: localhost:8080

      HTTP

      assert_equal 'HTTP/1.0', Pigeon::Request.read(StringIO.new(header)).http_version
    end

    it 'leaves the body unread while exposing Expect: 100-continue' do
      header = <<~HTTP.gsub("\n", TestHelper::CRLF)
        POST / HTTP/1.1
        Host: localhost:8080
        Expect: 100-Continue
        Content-Length: 5

      HTTP
      io = StringIO.new("#{header}Hello")
      reader = Pigeon::Request.read_head(io)

      assert_predicate reader, :expects_continue?
      assert_equal header.bytesize, io.pos
      request = reader.read
      assert_same reader.read_head, request.head
      assert_equal 'Hello', request.body
    end

    it 'uses numeric HTTP/1.1 behavior when the version contains leading zeros' do
      header = <<~HTTP.gsub("\n", TestHelper::CRLF)
        POST / HTTP/01.01
        Host: localhost:8080
        Expect: 100-continue
        Content-Length: 5

      HTTP
      reader = Pigeon::Request.read_head(StringIO.new("#{header}Hello"))

      assert_predicate reader, :expects_continue?
      request = reader.read
      assert_predicate request, :persistent?
      assert_equal 'HTTP/1.1', request.http_version
      assert_equal Pigeon::HTTPVersion.new(major: 1, minor: 1), request.head.http_version
    end

    it 'rejects an unsupported expectation before reading the body' do
      header = <<~HTTP.gsub("\n", TestHelper::CRLF)
        POST / HTTP/1.1
        Host: localhost:8080
        Expect: other
        Content-Length: 5

      HTTP
      io = StringIO.new("#{header}Hello")

      assert_raises(Pigeon::ExpectationFailed) { Pigeon::Request.read_head(io) }
      assert_equal 'Hello', io.read
    end

    it 'rejects invalid body framing during the header phase' do
      header = <<~HTTP.gsub("\n", TestHelper::CRLF)
        POST / HTTP/1.1
        Host: localhost:8080
        Expect: 100-continue
        Content-Length: invalid

      HTTP
      assert_raises(Pigeon::ParseError) { Pigeon::Request.read_head(StringIO.new(header)) }
    end
  end

  describe '.read' do
    it 'allows persistence for HTTP/1.1 unless a Connection field includes close' do
      first_request = <<~HTTP.gsub("\n", TestHelper::CRLF)
        GET / HTTP/1.1
        Host: localhost:8080

      HTTP
      second_request = <<~HTTP.gsub("\n", TestHelper::CRLF)
        GET /next HTTP/1.1
        Host: localhost:8080
        Connection: example
        Connection: another, Close

      HTTP
      io = StringIO.new(first_request + second_request)

      assert_predicate Pigeon::Request.read(io), :persistent?
      refute_predicate Pigeon::Request.read(io), :persistent?
    end

    it 'decodes a chunked body and leaves the next request unread' do
      raw_request = <<~HTTP.gsub("\n", TestHelper::CRLF)
        POST /hello HTTP/1.1
        Host: localhost:8080
        Transfer-Encoding: Chunked

        F
        こんにちは
        1
        !
        0
        X-Note: done

      HTTP
      next_request = <<~HTTP.gsub("\n", TestHelper::CRLF)
        GET /next HTTP/1.1
        Host: localhost:8080

      HTTP
      io = StringIO.new(raw_request + next_request)

      request = Pigeon::Request.read(io)

      assert_equal 'こんにちは!'.bytes, request.body.bytes
      assert_equal next_request, io.read
    end

    it 'rejects a request with both Transfer-Encoding and Content-Length' do
      raw_request = <<~HTTP.gsub("\n", TestHelper::CRLF)
        POST /hello HTTP/1.1
        Host: localhost:8080
        Transfer-Encoding: chunked
        Content-Length: 0

        0

      HTTP
      io = StringIO.new(raw_request)

      error = assert_raises(Pigeon::ParseError) { Pigeon::Request.read(io) }

      assert_equal 'Conflicting Transfer-Encoding and Content-Length', error.message
    end

    it 'reads the declared number of body bytes and leaves the next request unread' do
      header = <<~HTTP.gsub("\n", TestHelper::CRLF)
        POST /hello HTTP/1.1
        Host: localhost:8080
        cOnTeNt-LeNgTh: 15

      HTTP
      body = 'こんにちは'
      next_request = <<~HTTP.gsub("\n", TestHelper::CRLF)
        GET /next HTTP/1.1
        Host: localhost:8080

      HTTP
      io = StringIO.new(header + body + next_request)

      request = Pigeon::Request.read(io)

      assert_equal body.bytes, request.body.bytes
      assert_equal next_request, io.read
    end

    it 'returns an empty body when Content-Length is absent' do
      header = <<~HTTP.gsub("\n", TestHelper::CRLF)
        GET / HTTP/1.1
        Host: localhost:8080

      HTTP
      io = StringIO.new(header + header)

      request = Pigeon::Request.read(io)

      assert_equal '', request.body
      assert_equal header, io.read
    end

    it 'returns an empty body when Content-Length is zero' do
      header = <<~HTTP.gsub("\n", TestHelper::CRLF)
        POST / HTTP/1.1
        Host: localhost:8080
        Content-Length: 0

      HTTP
      next_request = <<~HTTP.gsub("\n", TestHelper::CRLF)
        GET /next HTTP/1.1
        Host: localhost:8080

      HTTP
      io = StringIO.new(header + next_request)

      request = Pigeon::Request.read(io)

      assert_equal '', request.body
      assert_equal next_request, io.read
    end

    it 'rejects EOF before the declared body length' do
      header = <<~HTTP.gsub("\n", TestHelper::CRLF)
        POST / HTTP/1.1
        Host: localhost:8080
        Content-Length: 6

      HTTP
      io = StringIO.new("#{header}Hello")

      assert_raises(Pigeon::ParseError) { Pigeon::Request.read(io) }
    end
  end

  describe '.parse' do
    describe 'with a valid request' do
      it 'extracts the method, target, and host' do
        raw_request = <<~HTTP.gsub("\n", TestHelper::CRLF)
          GET / HTTP/1.1
          Host: localhost:8080
          Connection: close

        HTTP

        request = Pigeon::Request.parse(raw_request)

        assert_equal 'GET', request.method
        assert_equal '/', request.target
        assert_equal 'localhost:8080', request.host
      end

      it 'accepts mixed-case Host header names' do
        raw_request = <<~HTTP.gsub("\n", TestHelper::CRLF)
          GET / HTTP/1.1
          hOsT: localhost:8080
          Connection: close

        HTTP

        request = Pigeon::Request.parse(raw_request)

        assert_equal 'localhost:8080', request.host
      end

      it 'finds Host after Connection' do
        raw_request = <<~HTTP.gsub("\n", TestHelper::CRLF)
          GET /hello HTTP/1.1
          Connection: close
          Host: localhost:8080

        HTTP

        request = Pigeon::Request.parse(raw_request)

        assert_equal 'GET', request.method
        assert_equal 'localhost:8080', request.host
        assert_equal '/hello', request.target
      end

      it 'preserves the HTTP version' do
        raw_request = <<~HTTP.gsub("\n", TestHelper::CRLF)
          GET / HTTP/1.0
          Host: localhost:8080

        HTTP

        request = Pigeon::Request.parse(raw_request)

        assert_equal 'HTTP/1.0', request.http_version
      end
    end

    describe 'with an invalid request line' do
      it 'rejects extra components' do
        raw_request = <<~HTTP.gsub("\n", TestHelper::CRLF)
          GET / HTTP/1.1 extra
          Host: localhost:8080

        HTTP

        error = assert_raises(Pigeon::ParseError) do
          Pigeon::Request.parse(raw_request)
        end

        assert_equal 'Request line must contain Method, Request-URI, HTTP-Version', error.message
      end

      it 'rejects missing components' do
        raw_request = <<~HTTP.gsub("\n", TestHelper::CRLF)
          GET /
          Host: localhost:8080

        HTTP

        error = assert_raises(Pigeon::ParseError) do
          Pigeon::Request.parse(raw_request)
        end

        assert_equal 'Request line must contain Method, Request-URI, HTTP-Version', error.message
      end

      it 'rejects invalid HTTP version' do
        raw_request = <<~HTTP.gsub("\n", TestHelper::CRLF)
          GET / INVALID
          HOST: localhost:8080

        HTTP

        error = assert_raises(Pigeon::ParseError) do
          Pigeon::Request.parse(raw_request)
        end

        assert_equal 'Invalid HTTP version', error.message
      end

      it 'rejects an HTTP version without a minor number' do
        raw_request = <<~HTTP.gsub("\n", TestHelper::CRLF)
          GET / HTTP/1
          Host: localhost:8080

        HTTP

        error = assert_raises(Pigeon::ParseError) do
          Pigeon::Request.parse(raw_request)
        end

        assert_equal 'Invalid HTTP version', error.message
      end
    end

    describe 'with invalid headers' do
      it 'rejects field names containing spaces' do
        raw_request = <<~HTTP.gsub("\n", TestHelper::CRLF)
          GET / HTTP/1.1
          Host: localhost:8080
          Invalid Header: value

        HTTP

        error = assert_raises(Pigeon::ParseError) do
          Pigeon::Request.parse(raw_request)
        end

        assert_equal 'Header field name must be a token', error.message
      end

      it 'rejects empty field names' do
        raw_request = <<~HTTP.gsub("\n", TestHelper::CRLF)
          GET / HTTP/1.1
          Host: localhost:8080
          : value

        HTTP

        error = assert_raises(Pigeon::ParseError) do
          Pigeon::Request.parse(raw_request)
        end

        assert_equal 'Header must have a field name', error.message
      end

      it 'rejects header lines without a colon' do
        raw_request = <<~HTTP.gsub("\n", TestHelper::CRLF)
          GET / HTTP/1.1
          Host: localhost:8080
          Invalid-Header

        HTTP

        error = assert_raises(Pigeon::ParseError) do
          Pigeon::Request.parse(raw_request)
        end

        assert_equal 'Header line must contain a colon', error.message
      end

      it 'rejects a missing Host header' do
        raw_request = <<~HTTP.gsub("\n", TestHelper::CRLF)
          GET / HTTP/1.1
          Connection: close

        HTTP

        error = assert_raises(Pigeon::ParseError) do
          Pigeon::Request.parse(raw_request)
        end

        assert_equal 'Header must contain host', error.message
      end
    end

    describe 'with empty input' do
      it 'rejects an empty string' do
        error = assert_raises(Pigeon::ParseError) do
          Pigeon::Request.parse('')
        end

        assert_equal 'Empty request', error.message
      end
    end

    describe 'with an incomplete message' do
      it 'rejects a missing header terminator' do
        raw_request = <<~HTTP.gsub("\n", TestHelper::CRLF)
          GET / HTTP/1.1
          Host: localhost:8080
          Connection: close
        HTTP

        error = assert_raises(Pigeon::ParseError) do
          Pigeon::Request.parse(raw_request)
        end

        assert_equal 'Missing header terminator', error.message
      end
    end
  end
end
