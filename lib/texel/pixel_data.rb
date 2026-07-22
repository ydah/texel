# frozen_string_literal: true

module Texel
  module PixelData
    MAX_VALUES = { u8: 255, u16: 65_535, f32: 1.0 }.freeze
    UNPACK_DIRECTIVES = { u8: "C*", u16: "S<*", f32: "e*" }.freeze
    PACK_DIRECTIVES = { u8: "C*", u16: "S<*", f32: "e*" }.freeze

    module_function

    def unpack(data, dtype)
      data.unpack(UNPACK_DIRECTIVES.fetch(dtype))
    end

    def pack(values, dtype)
      values.pack(PACK_DIRECTIVES.fetch(dtype)).b
    end

    def normalize(value, dtype)
      value.to_f / MAX_VALUES.fetch(dtype)
    end

    def denormalize(value, dtype)
      maximum = MAX_VALUES.fetch(dtype)
      clamped = value.clamp(0.0, 1.0)
      return clamped if dtype == :f32

      (clamped * maximum).round
    end

    def cast(value, dtype)
      return value.to_f if dtype == :f32

      value.round.clamp(0, MAX_VALUES.fetch(dtype))
    end

    def convert_dtype(values, source, target)
      return values if source == target

      values.map { |value| denormalize(normalize(value, source), target) }
    end

    def convert_channels(values, pixel_count, source_channels, target_channels, dtype)
      return values if source_channels == target_channels

      maximum = MAX_VALUES.fetch(dtype)
      result = Array.new(pixel_count * target_channels)
      pixel_count.times do |pixel_index|
        source = values.slice(pixel_index * source_channels, source_channels)
        target = channel_values(source, source_channels, target_channels, maximum, dtype)
        result[pixel_index * target_channels, target_channels] = target
      end
      result
    end

    def channel_values(source, source_channels, target_channels, maximum, dtype)
      red, green, blue, alpha = rgba_values(source, source_channels, maximum)
      gray = cast((red * 0.299) + (green * 0.587) + (blue * 0.114), dtype)

      case target_channels
      when 1 then [gray]
      when 2 then [gray, alpha]
      when 3 then [red, green, blue]
      when 4 then [red, green, blue, alpha]
      end
    end
    private_class_method :channel_values

    def rgba_values(source, source_channels, maximum)
      case source_channels
      when 1 then [source[0], source[0], source[0], maximum]
      when 2 then [source[0], source[0], source[0], source[1]]
      when 3 then [source[0], source[1], source[2], maximum]
      when 4 then source
      end
    end
    private_class_method :rgba_values
  end
end
