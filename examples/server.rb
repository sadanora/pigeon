# frozen_string_literal: true

require 'socket'
require_relative '../lib/pigeon'

def build_response(status_code, reason_phrase, body)
  head = Pigeon::Response::Head.new(
    status_code:,
    reason_phrase:,
    headers: [['content-type', 'text/plain']]
  )
  Pigeon::Response.new(head:, body:)
end

def log_request(request)
  puts "Method: #{request.method}"
  puts "Target: #{request.target}"
  puts "Host: #{request.host}"
end

def handle_connection(socket)
  until socket.eof?
    request = Pigeon::Request.read(socket)
    log_request(request)

    response = build_response(200, 'OK', 'Hello')
    close_connection = !request.persistent?
    socket.write(response.to_http(request_method: request.method, close_connection:))
    break if close_connection
  end
rescue Pigeon::ParseError => e
  warn e.message

  socket.write(build_response(400, 'Bad Request', 'Bad Request').to_http)
end

TCPServer.open('127.0.0.1', 8080) do |server|
  puts 'Waiting on 127.0.0.1:8080...'
  socket = server.accept
  begin
    handle_connection(socket)
  ensure
    socket.close
  end
end
