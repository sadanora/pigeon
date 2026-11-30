# frozen_string_literal: true

require_relative '../test_helper'
require 'pigeon'

describe Pigeon::Response do
  let(:crlf) { "\r\n" }

  describe '#to_http' do
    it 'serializes a response' do
      header = <<~HTTP.gsub("\n", crlf)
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
      response = Pigeon::Response.new(head:, body: 'Hello')

      assert_equal expected, response.to_http
    end
  end
end
