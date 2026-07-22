# frozen_string_literal: true

module Texel
  module Codecs
    class Qoi < Codec
      MAGIC = "qoif".b
      END_MARKER = "\0\0\0\0\0\0\0\1".b
      HEADER_SIZE = 14
      INDEX_SIZE = 64
      MAX_PIXELS = 1 << 28

      class << self
        def can_decode?(format)
          format == :qoi
        end

        def can_encode?(format)
          format == :qoi
        end

        def info(bytes, format: :qoi, **)
          width, height, channels, = parse_header(bytes)
          Info.new(width: width, height: height, channels: channels, format: format)
        end

        def decode(bytes, channels: nil, dtype: nil, **)
          width, height, source_channels, color_space = parse_header(bytes)
          rgba = decode_pixels(bytes, width * height)
          image = Image.new(
            width: width,
            height: height,
            channels: 4,
            dtype: :u8,
            color_space: color_space,
            data: rgba
          )
          image.convert(channels: channels || source_channels, dtype: dtype || :u8)
        rescue DecodeError
          raise
        rescue StandardError => e
          raise DecodeError, "invalid QOI image: #{e.message}"
        end

        def encode(image, _format = :qoi, **)
          prepared = prepare_image(image)
          output = MAGIC + [prepared.width, prepared.height].pack("N2") +
            [prepared.channels, prepared.color_space == :linear ? 1 : 0].pack("C2")
          encode_pixels(prepared, output)
          output << END_MARKER
        rescue EncodeError
          raise
        rescue StandardError => e
          raise EncodeError, "could not encode QOI image: #{e.message}"
        end

        private

        def parse_header(bytes)
          unless bytes.bytesize >= HEADER_SIZE + END_MARKER.bytesize && bytes.start_with?(MAGIC)
            raise DecodeError, "invalid QOI header"
          end

          width, height = bytes.byteslice(4, 8).unpack("N2")
          channels, color_space = bytes.byteslice(12, 2).unpack("C2")
          raise DecodeError, "QOI dimensions must be positive" unless width.positive? && height.positive?
          raise DecodeError, "QOI dimensions are too large" if width * height > MAX_PIXELS
          raise DecodeError, "QOI channels must be 3 or 4" unless [3, 4].include?(channels)
          raise DecodeError, "invalid QOI color space tag" unless [0, 1].include?(color_space)

          [width, height, channels, color_space.zero? ? :srgb : :linear]
        end

        def decode_pixels(bytes, pixel_count)
          index = Array.new(INDEX_SIZE) { [0, 0, 0, 0] }
          pixel = [0, 0, 0, 255]
          output = String.new(capacity: [pixel_count * 4, 1 << 20].min, encoding: Encoding::BINARY)
          offset = HEADER_SIZE
          run = 0

          pixel_count.times do
            if run.positive?
              run -= 1
            else
              pixel, offset, run = decode_opcode(bytes, offset, pixel, index)
            end
            index[pixel_hash(pixel)] = pixel.dup
            pixel.each { |component| output << component }
          end
          raise DecodeError, "QOI run exceeds the declared pixel count" if run.positive?

          validate_trailer!(bytes, offset)
          output.freeze
        end

        def decode_opcode(bytes, offset, previous, index)
          byte = byte_at!(bytes, offset)
          offset += 1
          return decode_rgb(bytes, offset, previous) if byte == 0xfe
          return decode_rgba(bytes, offset) if byte == 0xff

          case byte & 0xc0
          when 0x00 then [index.fetch(byte & 0x3f).dup, offset, 0]
          when 0x40 then [decode_diff(byte, previous), offset, 0]
          when 0x80 then decode_luma(bytes, offset, byte, previous)
          when 0xc0 then [previous, offset, byte & 0x3f]
          end
        end

        def decode_rgb(bytes, offset, previous)
          rgb = bytes.byteslice(offset, 3)&.bytes
          raise DecodeError, "truncated QOI RGB opcode" unless rgb&.length == 3

          [[*rgb, previous[3]], offset + 3, 0]
        end

        def decode_rgba(bytes, offset)
          rgba = bytes.byteslice(offset, 4)&.bytes
          raise DecodeError, "truncated QOI RGBA opcode" unless rgba&.length == 4

          [rgba, offset + 4, 0]
        end

        def decode_diff(byte, previous)
          [
            (previous[0] + (((byte >> 4) & 0x03) - 2)) & 0xff,
            (previous[1] + (((byte >> 2) & 0x03) - 2)) & 0xff,
            (previous[2] + ((byte & 0x03) - 2)) & 0xff,
            previous[3]
          ]
        end

        def decode_luma(bytes, offset, byte, previous)
          second = byte_at!(bytes, offset)
          green_difference = (byte & 0x3f) - 32
          red_difference = green_difference + ((second >> 4) - 8)
          blue_difference = green_difference + ((second & 0x0f) - 8)
          pixel = [
            (previous[0] + red_difference) & 0xff,
            (previous[1] + green_difference) & 0xff,
            (previous[2] + blue_difference) & 0xff,
            previous[3]
          ]
          [pixel, offset + 1, 0]
        end

        def validate_trailer!(bytes, offset)
          trailer = bytes.byteslice(offset, END_MARKER.bytesize)
          raise DecodeError, "invalid or missing QOI end marker" unless trailer == END_MARKER
          return if offset + END_MARKER.bytesize == bytes.bytesize

          raise DecodeError, "unexpected data after QOI end marker"
        end

        def byte_at!(bytes, offset)
          bytes.getbyte(offset) || raise(DecodeError, "truncated QOI pixel data")
        end

        def prepare_image(image)
          channels = [3, 4].include?(image.channels) ? image.channels : 4
          image.convert(channels: channels, dtype: :u8)
        end

        def encode_pixels(image, output)
          index = Array.new(INDEX_SIZE) { [0, 0, 0, 0] }
          previous = [0, 0, 0, 255]
          run = 0
          pixel_count = image.width * image.height

          pixel_count.times do |pixel_index|
            offset = pixel_index * image.channels
            pixel = image.channels.times.map { |channel| image.data.getbyte(offset + channel) }
            pixel << 255 if image.channels == 3
            if pixel == previous
              run += 1
              if run == 62 || pixel_index == pixel_count - 1
                output << (0xc0 | (run - 1))
                run = 0
              end
              next
            end

            if run.positive?
              output << (0xc0 | (run - 1))
              run = 0
            end
            encode_pixel(output, pixel, previous, index)
            index[pixel_hash(pixel)] = pixel
            previous = pixel
          end
        end

        def encode_pixel(output, pixel, previous, index)
          index_position = pixel_hash(pixel)
          if index[index_position] == pixel
            output << index_position
          elsif pixel[3] != previous[3]
            output << 0xff << pixel.pack("C4")
          else
            encode_rgb_difference(output, pixel, previous)
          end
        end

        def encode_rgb_difference(output, pixel, previous)
          red = pixel[0] - previous[0]
          green = pixel[1] - previous[1]
          blue = pixel[2] - previous[2]
          if [red, green, blue].all? { |difference| difference.between?(-2, 1) }
            output << (0x40 | ((red + 2) << 4) | ((green + 2) << 2) | (blue + 2))
            return
          end

          red_green = red - green
          blue_green = blue - green
          if green.between?(-32, 31) && red_green.between?(-8, 7) && blue_green.between?(-8, 7)
            output << (0x80 | (green + 32)) << (((red_green + 8) << 4) | (blue_green + 8))
            return
          end

          output << 0xfe << pixel.first(3).pack("C3")
        end

        def pixel_hash(pixel)
          ((pixel[0] * 3) + (pixel[1] * 5) + (pixel[2] * 7) + (pixel[3] * 11)) % INDEX_SIZE
        end
      end
    end
  end
end
