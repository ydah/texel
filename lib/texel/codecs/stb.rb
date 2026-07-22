# frozen_string_literal: true

module Texel
  module Codecs
    class Stb < Codec
      DECODE_FORMATS = %i[png jpg jpeg bmp tga gif psd hdr].freeze
      ENCODE_FORMATS = %i[png jpg jpeg bmp tga hdr].freeze

      class << self
        def can_decode?(format)
          DECODE_FORMATS.include?(format) && Native.available?
        end

        def can_encode?(format)
          ENCODE_FORMATS.include?(format) && Native.available?
        end

        def info(bytes, format:, **)
          width, height, channels, = metadata(bytes)
          Info.new(width: width, height: height, channels: channels, format: format)
        end

        def decode(bytes, channels: nil, dtype: nil, format:, **)
          width, height, source_channels, sixteen_bit, hdr = metadata(bytes)
          target_channels = channels || source_channels
          target_dtype = dtype || default_dtype(sixteen_bit, hdr)
          storage_dtype = if hdr
                            :f32
                          elsif target_dtype == :f32
                            sixteen_bit ? :u16 : :u8
                          else
                            target_dtype
                          end
          data = Native.decode(bytes, target_channels, storage_dtype)
          image = Image.new(
            width: width,
            height: height,
            channels: target_channels,
            dtype: storage_dtype,
            color_space: hdr || format == :hdr ? :linear : :srgb,
            data: data
          )
          image.convert(dtype: target_dtype)
        rescue Native::OperationError => e
          raise DecodeError, "could not decode #{format.to_s.upcase}: #{e.message}"
        end

        def encode(image, format, quality: 90, **)
          format = :jpg if format == :jpeg
          validate_quality!(quality) if format == :jpg
          prepared = prepare_for_encoding(image, format)
          Native.encode(
            prepared.data, format, prepared.width, prepared.height, prepared.channels,
            prepared.dtype, format == :png ? prepared.row_bytes : quality
          )
        rescue Native::OperationError => e
          raise EncodeError, "could not encode #{format.to_s.upcase}: #{e.message}"
        end

        private

        def metadata(bytes)
          width, height, channels, sixteen_bit, hdr = Native.metadata(bytes)
          raise Native::OperationError, "unsupported or corrupt image" unless width.positive? && height.positive?

          [width, height, channels, sixteen_bit, hdr]
        end

        def default_dtype(sixteen_bit, hdr)
          return :f32 if hdr
          return :u16 if sixteen_bit

          :u8
        end

        def prepare_for_encoding(image, format)
          if format == :hdr
            prepared = image.convert(dtype: :f32)
            return prepared unless [2, 4].include?(prepared.channels)

            return prepared.convert(channels: prepared.channels - 1)
          end
          if image.dtype == :u16
            raise FormatError, "stb_image_write cannot encode 16-bit #{format.to_s.upcase}; convert to :u8 first"
          end

          prepared = image.convert(dtype: :u8)
          if format == :bmp && prepared.channels == 2
            return prepared.convert(channels: 4)
          end
          return prepared unless format == :jpg && [2, 4].include?(prepared.channels)

          prepared.convert(channels: prepared.channels == 2 ? 1 : 3)
        end

        def validate_quality!(quality)
          return if quality.is_a?(Integer) && quality.between?(1, 100)

          raise FormatError, "JPEG quality must be an integer between 1 and 100"
        end
      end
    end
  end
end
