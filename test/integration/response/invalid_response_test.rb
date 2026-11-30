# frozen_string_literal: true

require_relative '../../test_helper'
require 'pigeon'
require 'stringio'

describe Pigeon::Response do
  describe 'invalid or unsupported responses' do
    describe 'receiving an invalid message from an IO' do
      it 'rejects a nonnumeric Content-Length' do
        header = <<~HTTP.gsub("\n", TestHelper::CRLF)
          HTTP/1.1 200 OK
          Content-Type: text/plain
          Content-Length: abc

        HTTP
        io = StringIO.new("#{header}Hello")

        error = assert_raises(Pigeon::ParseError) do
          Pigeon::Response.read(io)
        end

        assert_equal 'Invalid Content-Length', error.message
      end

      it 'rejects an empty IO' do
        io = StringIO.new('')

        error = assert_raises(Pigeon::ParseError) do
          Pigeon::Response.read(io)
        end

        assert_equal 'Empty response', error.message
      end

      it 'rejects a missing header terminator' do
        header = <<~HTTP.gsub("\n", TestHelper::CRLF)
          HTTP/1.1 200 OK
          Content-Type: text/plain
          Content-Length: 0
        HTTP
        io = StringIO.new(header)

        error = assert_raises(Pigeon::ParseError) do
          Pigeon::Response.read(io)
        end

        assert_equal 'Missing header terminator', error.message
      end
    end

    describe 'receiving unsupported message framing' do
      it 'rejects a 200 response without headers' do
        header = <<~HTTP.gsub("\n", TestHelper::CRLF)
          HTTP/1.1 200 OK

        HTTP
        io = StringIO.new("#{header}Hello")

        error = assert_raises(Pigeon::ParseError) do
          Pigeon::Response.read(io)
        end

        assert_equal 'Content-Length is required by read', error.message
      end

      it 'rejects a response without Content-Length' do
        header = <<~HTTP.gsub("\n", TestHelper::CRLF)
          HTTP/1.1 200 OK
          Content-Type: text/plain
          Connection: close

        HTTP
        io = StringIO.new("#{header}Hello")

        error = assert_raises(Pigeon::ParseError) do
          Pigeon::Response.read(io)
        end

        assert_equal 'Content-Length is required by read', error.message
      end

      it 'rejects a response with Transfer-Encoding' do
        header = <<~HTTP.gsub("\n", TestHelper::CRLF)
          HTTP/1.1 200 OK
          Content-Type: text/plain
          Transfer-Encoding: chunked

        HTTP
        body = <<~HTTP.gsub("\n", TestHelper::CRLF)
          5
          Hello
          0

        HTTP
        io = StringIO.new(header + body)

        error = assert_raises(Pigeon::ParseError) do
          Pigeon::Response.read(io)
        end

        assert_equal 'Transfer-Encoding is not supported by read', error.message
      end
    end

    describe 'parsing an invalid status line' do
      it 'rejects a status code with fewer than three digits' do
        header = <<~HTTP.gsub("\n", TestHelper::CRLF)
          HTTP/1.1 20 OK
          Content-Type: text/plain
          Content-Length: 5
          Connection: close

        HTTP
        body = 'Hello'
        raw_response = header + body

        error = assert_raises(Pigeon::ParseError) do
          Pigeon::Response.parse(raw_response)
        end

        assert_equal 'Invalid Status Code', error.message
      end

      it 'rejects a status code with more than three digits' do
        header = <<~HTTP.gsub("\n", TestHelper::CRLF)
          HTTP/1.1 2000 OK
          Content-Type: text/plain
          Content-Length: 5
          Connection: close

        HTTP
        body = 'Hello'
        raw_response = header + body

        error = assert_raises(Pigeon::ParseError) do
          Pigeon::Response.parse(raw_response)
        end

        assert_equal 'Invalid Status Code', error.message
      end

      it 'rejects a nonnumeric status code' do
        header = <<~HTTP.gsub("\n", TestHelper::CRLF)
          HTTP/1.1 abc OK
          Content-Type: text/plain
          Content-Length: 5
          Connection: close

        HTTP
        body = 'Hello'
        raw_response = header + body

        error = assert_raises(Pigeon::ParseError) do
          Pigeon::Response.parse(raw_response)
        end

        assert_equal 'Invalid Status Code', error.message
      end

      it 'rejects an invalid HTTP version' do
        header = <<~HTTP.gsub("\n", TestHelper::CRLF)
          INVALID 200 OK
          Content-Type: text/plain
          Content-Length: 5
          Connection: close

        HTTP
        body = 'Hello'
        raw_response = header + body

        error = assert_raises(Pigeon::ParseError) do
          Pigeon::Response.parse(raw_response)
        end

        assert_equal 'Invalid HTTP version', error.message
      end

      it 'rejects an HTTP version without a minor number' do
        header = <<~HTTP.gsub("\n", TestHelper::CRLF)
          HTTP/1 200 OK
          Content-Type: text/plain
          Content-Length: 5
          Connection: close

        HTTP
        body = 'Hello'
        raw_response = header + body

        error = assert_raises(Pigeon::ParseError) do
          Pigeon::Response.parse(raw_response)
        end

        assert_equal 'Invalid HTTP version', error.message
      end
    end

    describe 'parsing invalid headers' do
      it 'rejects a nonnumeric Content-Length' do
        header = <<~HTTP.gsub("\n", TestHelper::CRLF)
          HTTP/1.1 200 OK
          Content-Type: text/plain
          Content-Length: abc
          Connection: close

        HTTP
        body = 'Hello'
        raw_response = header + body

        error = assert_raises(Pigeon::ParseError) do
          Pigeon::Response.parse(raw_response)
        end

        assert_equal 'Invalid Content-Length', error.message
      end

      it 'rejects a negative Content-Length' do
        header = <<~HTTP.gsub("\n", TestHelper::CRLF)
          HTTP/1.1 200 OK
          Content-Type: text/plain
          Content-Length: -5
          Connection: close

        HTTP
        body = 'Hello'
        raw_response = header + body

        error = assert_raises(Pigeon::ParseError) do
          Pigeon::Response.parse(raw_response)
        end

        assert_equal 'Invalid Content-Length', error.message
      end

      it 'rejects an empty Content-Length' do
        header = <<~HTTP.gsub("\n", TestHelper::CRLF)
          HTTP/1.1 200 OK
          Content-Type: text/plain
          Content-Length:
          Connection: close

        HTTP
        body = 'Hello'
        raw_response = header + body

        error = assert_raises(Pigeon::ParseError) do
          Pigeon::Response.parse(raw_response)
        end

        assert_equal 'Invalid Content-Length', error.message
      end

      it 'rejects empty field names' do
        header = <<~HTTP.gsub("\n", TestHelper::CRLF)
          HTTP/1.1 200 OK
          Content-Type: text/plain
          Content-Length: 5
          Connection: close
          : value

        HTTP
        body = 'Hello'
        raw_response = header + body

        error = assert_raises(Pigeon::ParseError) do
          Pigeon::Response.parse(raw_response)
        end

        assert_equal 'Header must have a field name', error.message
      end

      it 'rejects field names containing spaces' do
        header = <<~HTTP.gsub("\n", TestHelper::CRLF)
          HTTP/1.1 200 OK
          Content-Type: text/plain
          Content-Length: 5
          Connection: close
          Invalid Header: value

        HTTP
        body = 'Hello'
        raw_response = header + body

        error = assert_raises(Pigeon::ParseError) do
          Pigeon::Response.parse(raw_response)
        end

        assert_equal 'Header field name must be a token', error.message
      end
    end

    describe 'parsing an empty or incomplete message' do
      it 'rejects an empty string' do
        error = assert_raises(Pigeon::ParseError) do
          Pigeon::Response.parse('')
        end

        assert_equal 'Empty response', error.message
      end

      it 'rejects a missing header terminator' do
        raw_response = <<~HTTP.gsub("\n", TestHelper::CRLF)
          HTTP/1.1 200 OK
          Content-Type: text/plain
          Content-Length: 0
          Connection: close
        HTTP

        error = assert_raises(Pigeon::ParseError) do
          Pigeon::Response.parse(raw_response)
        end

        assert_equal 'Missing header terminator', error.message
      end
    end
  end
end
