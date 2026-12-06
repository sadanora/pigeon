# frozen_string_literal: true

require 'socket'
require_relative '../lib/pigeon'

request = Pigeon::Request.new(
  method: 'GET',
  target: '/',
  host: 'localhost:8080'
)

socket = TCPSocket.new('127.0.0.1', 8080)

begin
  socket.write(request.to_http)

  response = loop do
    received = Pigeon::Response.read(socket, request_method: request.method)
    status = received.head.status_code
    break received if status == 101 || !(100..199).cover?(status)
  end
  puts "Status: #{response.head.status_code} #{response.head.reason_phrase}"
  puts "Content-Type: #{response.head.content_type}"
  puts response.body
ensure
  socket.close
end
