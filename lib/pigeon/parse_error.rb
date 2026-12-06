# frozen_string_literal: true

module Pigeon
  class ParseError < StandardError
  end

  class ExpectationFailed < ParseError
  end

  class UnsupportedHttpVersion < ParseError
  end
end
