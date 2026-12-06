# frozen_string_literal: true

module Pigeon
  class Response
    attr_reader :head, :body

    def initialize(head:, body:)
      @head = head
      @body = body
    end

    # ref: https://www.rfc-editor.org/info/rfc2616/#section-6
    # After receiving and interpreting a request message, a server responds with an HTTP response message.
    # Response      = Status-Line               ; Section 6.1
    #                 *(( general-header        ; Section 4.5
    #                   | response-header       ; Section 6.2
    #                   | entity-header ) CRLF) ; Section 7.1
    #                 CRLF
    #                 [ message-body ]          ; Section 7.2
    def to_http(request_method: nil, close_connection: true)
      serialize_head(content_length_header, close_connection:) + body_to_send(request_method:)
    end

    def write_chunked(io, request_http_version:, request_method: nil, close_connection: true)
      if bodyless?(request_method)
        io.write(serialize_head(nil, close_connection:))
        return
      end

      request_version = HTTPVersion.parse(request_http_version)
      # The status line uses the version string verbatim. RFC 2616 §3.1 forbids leading zeros on send.
      unless @head.http_version == 'HTTP/1.1' && request_version&.http_1_1_or_later?
        raise ArgumentError, 'Chunked transfer requires HTTP/1.1'
      end

      io.write(serialize_head('Transfer-Encoding: chunked', close_connection:))
      ChunkedEncoder.new(io).write(@body)
    end

    def self.read(io, request_method: nil)
      Reader.new(io, request_method:).read
    end

    def self.parse(raw_response)
      Parser.parse(raw_response)
    end

    private

    def serialize_head(framing_header, close_connection:)
      headers = [
        "#{@head.http_version} #{@head.status_code} #{@head.reason_phrase}",
        ("Content-Type: #{@head.content_type}" unless @head.content_type.nil?),
        framing_header,
        ('Connection: close' if close_connection)
      ].compact

      headers.join(Pigeon::CRLF) + (Pigeon::CRLF * 2)
    end

    def content_length_header
      "Content-Length: #{@body.bytesize}" unless @head.bodyless?
    end

    def body_to_send(request_method:)
      bodyless?(request_method) ? '' : @body
    end

    def bodyless?(request_method)
      request_method == 'HEAD' || @head.bodyless?
    end
  end
end
