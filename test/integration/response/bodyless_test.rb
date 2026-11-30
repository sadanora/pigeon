# frozen_string_literal: true

require_relative '../../test_helper'
require 'pigeon'
require 'stringio'

describe Pigeon::Response do
  describe 'responses with status codes that forbid a body' do
    describe 'receiving an informational response' do
      it 'leaves the following response unread after a 100 response' do
        header = <<~HTTP.gsub("\n", TestHelper::CRLF)
          HTTP/1.1 100 Continue

        HTTP
        following_header = <<~HTTP.gsub("\n", TestHelper::CRLF)
          HTTP/1.1 200 OK
          Content-Type: text/plain
          Content-Length: 5

        HTTP
        following_response = "#{following_header}Hello"
        io = StringIO.new(header + following_response)

        response = Pigeon::Response.read(io)

        assert_equal '', response.body
        assert_equal header.bytesize, io.pos
        assert_equal following_response, io.read
      end

      it 'stops at the header terminator for a 199 response' do
        header = <<~HTTP.gsub("\n", TestHelper::CRLF)
          HTTP/1.1 199 Informational

        HTTP
        following_data = 'unread data'
        io = StringIO.new(header + following_data)

        response = Pigeon::Response.read(io)

        assert_equal '', response.body
        assert_equal header.bytesize, io.pos
        assert_equal following_data, io.read
      end
    end

    describe 'receiving a 204 response' do
      it 'stops at the header terminator for a 204 response' do
        header = <<~HTTP.gsub("\n", TestHelper::CRLF)
          HTTP/1.1 204 No Content

        HTTP
        following_data = 'unread data'
        io = StringIO.new(header + following_data)

        response = Pigeon::Response.read(io)

        assert_equal '', response.body
        assert_equal header.bytesize, io.pos
        assert_equal following_data, io.read
      end

      it 'stops at the header terminator for a 204 response with headers' do
        header = <<~HTTP.gsub("\n", TestHelper::CRLF)
          HTTP/1.1 204 No Content
          Date: Tue, 24 Nov 2026 00:00:00 GMT

        HTTP
        following_data = 'unread data'
        io = StringIO.new(header + following_data)

        response = Pigeon::Response.read(io)

        assert_equal '', response.body
        assert_equal header.bytesize, io.pos
        assert_equal following_data, io.read
      end
    end

    describe 'receiving a 304 response' do
      it 'stops at the header terminator for a 304 response' do
        header = <<~HTTP.gsub("\n", TestHelper::CRLF)
          HTTP/1.1 304 Not Modified
          Date: Wed, 25 Nov 2026 00:00:00 GMT

        HTTP
        following_data = 'unread data'
        io = StringIO.new(header + following_data)

        response = Pigeon::Response.read(io)

        assert_equal '', response.body
        assert_equal header.bytesize, io.pos
        assert_equal following_data, io.read
      end

      it 'does not use Content-Length as the body length of a 304 response' do
        header = <<~HTTP.gsub("\n", TestHelper::CRLF)
          HTTP/1.1 304 Not Modified
          Date: Wed, 25 Nov 2026 00:00:00 GMT
          Content-Length: 5

        HTTP
        following_data = 'unread data'
        io = StringIO.new(header + following_data)

        response = Pigeon::Response.read(io)

        assert_equal 5, response.head.content_length
        assert_equal '', response.body
        assert_equal header.bytesize, io.pos
        assert_equal following_data, io.read
      end
    end

    describe 'sending a response' do
      it 'omits the body and Content-Length for a 100 response' do
        expected = <<~HTTP.gsub("\n", TestHelper::CRLF)
          HTTP/1.1 100 Continue
          Connection: close

        HTTP
        head = Pigeon::Response::Head.new(status_code: 100, reason_phrase: 'Continue')
        response = Pigeon::Response.new(head:, body: 'Hello')

        assert_equal expected, response.to_http
      end

      it 'omits the body and Content-Length for a 199 response' do
        expected = <<~HTTP.gsub("\n", TestHelper::CRLF)
          HTTP/1.1 199 Informational
          Connection: close

        HTTP
        head = Pigeon::Response::Head.new(status_code: 199, reason_phrase: 'Informational')
        response = Pigeon::Response.new(head:, body: 'Hello')

        assert_equal expected, response.to_http
      end

      it 'omits the body and Content-Length for a 204 response' do
        expected = <<~HTTP.gsub("\n", TestHelper::CRLF)
          HTTP/1.1 204 No Content
          Connection: close

        HTTP
        head = Pigeon::Response::Head.new(status_code: 204, reason_phrase: 'No Content')
        response = Pigeon::Response.new(head:, body: 'Hello')

        assert_equal expected, response.to_http
        assert_equal 'Hello', response.body
      end

      it 'omits the body and Content-Length for a 304 response' do
        expected = <<~HTTP.gsub("\n", TestHelper::CRLF)
          HTTP/1.1 304 Not Modified
          Connection: close

        HTTP
        head = Pigeon::Response::Head.new(status_code: 304, reason_phrase: 'Not Modified')
        response = Pigeon::Response.new(head:, body: 'Hello')

        assert_equal expected, response.to_http
      end
    end
  end
end
