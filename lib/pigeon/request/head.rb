# frozen_string_literal: true

module Pigeon
  class Request::Head
    attr_reader :method, :target, :http_version, :host, :headers

    def initialize(method:, target:, http_version: 'HTTP/1.1', host:, headers: [%w[connection close]])
      @method = method
      @target = target
      @http_version = http_version
      @host = host
      @headers = headers
    end

    def header_values(field)
      @headers.filter_map { |name, value| value if name == field }
    end

    def major_version
      @http_version.delete_prefix('HTTP/').partition('.').first.to_i
    end

    def persistent?
      return false unless @http_version == 'HTTP/1.1'

      header_values('connection').none? do |value|
        value.split(',').any? { |token| token.strip.casecmp?('close') }
      end
    end

    def expects_continue?
      return false unless @http_version == 'HTTP/1.1'

      expectations = header_values('expect')
      return false if expectations.empty?
      return true if expectations.all? { |value| value.casecmp?('100-continue') }

      raise ExpectationFailed, 'Unsupported request expectation'
    end
  end
end
