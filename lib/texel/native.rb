# frozen_string_literal: true

module Texel
  module Native
    class OperationError < StandardError; end

    @available = false
    @load_error = nil

    class << self
      attr_reader :load_error

      def available?
        @available
      end

      def metadata(bytes)
        call_bridge(:metadata, bytes)
      end

      def decode(bytes, channels, dtype)
        call_bridge(:decode, bytes, channels || 0, dtype_code(dtype))
      end

      def encode(data, format, width, height, channels, dtype, quality)
        call_bridge(
          :encode, data, format_code(format), width, height, channels, dtype_code(dtype), Integer(quality)
        )
      end

      def resize(data, source_width, source_height, width, height, channels, dtype, srgb, filter, edge, premultiplied)
        call_bridge(
          :resize, data, source_width, source_height, width, height, channels, dtype_code(dtype),
          srgb, filter, edge, premultiplied
        )
      end

      def pack_f16(data)
        call_bridge(:pack_f16, data)
      end

      private

      def call_bridge(method, *arguments)
        raise OperationError, native_unavailable_message unless available?

        NativeBridge.public_send(method, *arguments)
      rescue RuntimeError => e
        raise OperationError, e.message
      end

      def native_unavailable_message
        detail = load_error&.message
        ["native extension is unavailable", detail].compact.join(": ")
      end

      def dtype_code(dtype)
        { u8: 0, u16: 1, f32: 2 }.fetch(dtype)
      end

      def format_code(format)
        { png: 0, jpg: 1, jpeg: 1, bmp: 2, tga: 3, hdr: 4 }.fetch(format)
      end
    end

    unless ENV["TEXEL_DISABLE_NATIVE"] == "1"
      load_errors = []
      ruby_abi = RUBY_VERSION.split(".").first(2).join(".")

      ["texel/#{ruby_abi}/texel_native", "texel/texel_native"].each do |extension|
        begin
          require extension
          @available = true
          break
        rescue LoadError => error
          load_errors << error
        end
      end

      unless @available
        begin
          require_relative "../../ext/texel/texel_native"
          @available = true
        rescue LoadError => development_error
          @load_error = development_error
          @load_error.set_backtrace(load_errors.first&.backtrace || development_error.backtrace)
        end
      end
    end
  end
end
