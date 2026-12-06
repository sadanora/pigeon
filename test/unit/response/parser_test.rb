# frozen_string_literal: true

require_relative '../../test_helper'
require 'pigeon'

describe Pigeon::Response::Parser do
  describe '.parse' do
    it 'extracts the status, content type, and body' do
      header = <<~HTTP.gsub("\n", TestHelper::CRLF)
        HTTP/1.1 200 OK
        Content-Type: text/plain
        Content-Length: 5
        Connection: close

      HTTP
      body = 'Hello'
      raw_response = header + body

      response = Pigeon::Response::Parser.parse(raw_response)
      assert_equal 200, response.head.status_code
      assert_equal 'OK', response.head.reason_phrase
      assert_equal 'text/plain', response.head.content_type
      assert_equal 'Hello', response.body
    end

    it 'rejects a body shorter than the declared Content-Length' do
      header = <<~HTTP.gsub("\n", TestHelper::CRLF)
        HTTP/1.1 200 OK
        Content-Type: text/plain
        Content-Length: 6
        Connection: close

      HTTP
      body = 'Hello'
      raw_response = header + body

      error = assert_raises(Pigeon::ParseError) do
        Pigeon::Response::Parser.parse(raw_response)
      end

      assert_equal 'Body is shorter than Content-Length', error.message
    end
  end

  describe '.parse_head' do
    it 'returns the parsed status and headers without a body' do
      head = <<~HTTP.gsub("\n", TestHelper::CRLF)
        HTTP/1.1 200 OK
        Content-Type: text/plain
        Content-Length: 5
        X-Note: first
        x-note: second

      HTTP

      parsed_head = Pigeon::Response::Parser.parse_head(head)

      assert_equal Pigeon::HTTPVersion.new(major: 1, minor: 1), parsed_head.http_version
      assert_equal 200, parsed_head.status_code
      assert_equal 'OK', parsed_head.reason_phrase
      assert_equal [
        ['content-type', 'text/plain'],
        ['content-length', '5'],
        %w[x-note first],
        %w[x-note second]
      ], parsed_head.headers
      assert_equal 'text/plain', parsed_head.content_type
      assert_equal 5, parsed_head.content_length
    end

    it 'rejects header lines without a colon' do
      head = <<~HTTP.gsub("\n", TestHelper::CRLF)
        HTTP/1.1 200 OK
        Invalid-Header

      HTTP

      error = assert_raises(Pigeon::ParseError) do
        Pigeon::Response::Parser.parse_head(head)
      end

      assert_equal 'Header line must contain a colon', error.message
    end
  end
end
