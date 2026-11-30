# frozen_string_literal: true

require_relative '../../test_helper'
require 'pigeon'

describe Pigeon::Response::Head do
  describe '#content_type' do
    it 'returns Content-Type when present' do
      head = Pigeon::Response::Head.new(
        status_code: 200,
        reason_phrase: 'OK',
        headers: [['x-note', 'example'], ['content-type', 'text/plain']]
      )

      assert_equal 'text/plain', head.content_type
    end

    it 'returns nil when Content-Type is absent' do
      head = Pigeon::Response::Head.new(status_code: 200, reason_phrase: 'OK')

      assert_nil head.content_type
    end
  end

  describe '#bodyless?' do
    it 'returns true for a status code that forbids a body' do
      head = Pigeon::Response::Head.new(status_code: 204, reason_phrase: 'No Content')

      assert_predicate head, :bodyless?
    end

    it 'returns false for a status code that allows a body' do
      head = Pigeon::Response::Head.new(status_code: 200, reason_phrase: 'OK')

      refute_predicate head, :bodyless?
    end
  end

  describe '#transfer_encoding?' do
    it 'returns true when Transfer-Encoding is present' do
      head = Pigeon::Response::Head.new(
        status_code: 200,
        reason_phrase: 'OK',
        headers: [['content-type', 'text/plain'], ['transfer-encoding', 'chunked']]
      )

      assert_predicate head, :transfer_encoding?
    end

    it 'returns false when Transfer-Encoding is absent' do
      head = Pigeon::Response::Head.new(status_code: 200, reason_phrase: 'OK')

      refute_predicate head, :transfer_encoding?
    end
  end
end
