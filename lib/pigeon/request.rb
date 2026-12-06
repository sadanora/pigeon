# frozen_string_literal: true

module Pigeon
  class Request
    attr_reader :head, :body

    def self.read(io)
      Reader.new(io, request_class: self).read
    end

    def self.read_head(io)
      reader = Reader.new(io, request_class: self)
      reader.read_head
      reader
    end

    def self.parse(raw_request)
      new(head: Parser.parse_head(raw_request))
    end

    def initialize(head: nil, body: '', **head_attributes)
      @head = head || Head.new(**head_attributes)
      @body = body
    end

    def method
      @head.method
    end

    def target
      @head.target
    end

    def http_version
      @head.http_version.to_s
    end

    def host
      @head.host
    end

    def persistent?
      @head.persistent?
    end

    # RFC 2616 §§4.1 and 5.1 define the message and request-line formats.
    def to_http
      <<~HTTP.gsub("\n", Pigeon::CRLF)
        #{method} #{target} #{http_version}
        Host: #{host}
        Connection: close

      HTTP
    end
  end
end
