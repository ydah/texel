# frozen_string_literal: true

module Texel
  module Resampler
    FILTER_CODES = { box: 1, triangle: 2, cubic: 3, mitchell: 5, lanczos: 7 }.freeze
    EDGE_CODES = { clamp: 0, reflect: 1, wrap: 2, zero: 3 }.freeze

    module_function

    def resize(image, width, height, filter:, edge:)
      if encoded_srgb_requires_linear_path?(image)
        linear = ColorTransform.linearize(image)
        resized = resize(linear, width, height, filter: filter, edge: edge)
        return ColorTransform.delinearize(resized, dtype: image.dtype)
      end

      if Native.available?
        data = Native.resize(
          image.data, image.width, image.height, width, height, image.channels, image.dtype,
          image.color_space == :srgb, FILTER_CODES.fetch(filter), EDGE_CODES.fetch(edge), image.premultiplied?
        )
        return image.dup_with(data: data, width: width, height: height)
      end

      resize_in_ruby(image, width, height)
    rescue Native::OperationError => e
      raise FormatError, "resize failed: #{e.message}"
    end

    def encoded_srgb_requires_linear_path?(image)
      image.color_space == :srgb && (image.dtype != :u8 || !Native.available?)
    end
    private_class_method :encoded_srgb_requires_linear_path?

    def resize_in_ruby(image, target_width, target_height)
      source = PixelData.unpack(image.data, image.dtype)
      output = Array.new(target_width * target_height * image.channels)
      target_height.times do |target_y|
        source_y = (((target_y + 0.5) * image.height / target_height) - 0.5).clamp(0, image.height - 1)
        y0, y1, vertical = interpolation_points(source_y, image.height)
        target_width.times do |target_x|
          source_x = (((target_x + 0.5) * image.width / target_width) - 0.5).clamp(0, image.width - 1)
          x0, x1, horizontal = interpolation_points(source_x, image.width)
          image.channels.times do |channel|
            output[((target_y * target_width) + target_x) * image.channels + channel] = interpolate(
              source, image, x0, x1, y0, y1, channel, horizontal, vertical
            )
          end
        end
      end
      image.dup_with(data: PixelData.pack(output, image.dtype), width: target_width, height: target_height)
    end
    private_class_method :resize_in_ruby

    def interpolation_points(position, size)
      lower = position.floor
      upper = [lower + 1, size - 1].min
      [lower, upper, position - lower]
    end
    private_class_method :interpolation_points

    def interpolate(source, image, x0, x1, y0, y1, channel, horizontal, vertical)
      top = mix(sample(source, image, x0, y0, channel), sample(source, image, x1, y0, channel), horizontal)
      bottom = mix(sample(source, image, x0, y1, channel), sample(source, image, x1, y1, channel), horizontal)
      PixelData.cast(mix(top, bottom, vertical), image.dtype)
    end
    private_class_method :interpolate

    def sample(source, image, x, y, channel)
      source[((y * image.width) + x) * image.channels + channel]
    end
    private_class_method :sample

    def mix(left, right, amount)
      left + ((right - left) * amount)
    end
    private_class_method :mix
  end
end
