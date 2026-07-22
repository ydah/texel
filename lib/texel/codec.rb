# frozen_string_literal: true

module Texel
  class Codec
    class << self
      def can_decode?(_format)
        false
      end

      def can_encode?(_format)
        false
      end

      def decode(_bytes, **)
        raise NotImplementedError
      end

      def info(_bytes, **)
        raise NotImplementedError
      end

      def encode(_image, _format, **)
        raise NotImplementedError
      end
    end
  end
end
