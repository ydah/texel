# frozen_string_literal: true

module Texel
  class Error < StandardError; end
  class DecodeError < Error; end
  class EncodeError < Error; end
  class FormatError < Error; end
  class MissingCodecError < Error; end
end
