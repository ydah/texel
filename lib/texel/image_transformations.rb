# frozen_string_literal: true

module Texel
  module ImageTransformations
    FILTERS = %i[box triangle cubic mitchell lanczos].freeze
    EDGES = %i[clamp reflect wrap zero].freeze

    def flip_y
      flipped = String.new(capacity: data.bytesize, encoding: Encoding::BINARY)
      (height - 1).downto(0) { |row| flipped << data.byteslice(row * row_bytes, row_bytes) }
      dup_with(data: flipped)
    end

    def convert(channels: self.channels, dtype: self.dtype)
      validate_conversion!(channels, dtype)
      return self if channels == self.channels && dtype == self.dtype

      values = PixelData.unpack(data, self.dtype)
      values = PixelData.convert_channels(values, width * height, self.channels, channels, self.dtype)
      values = PixelData.convert_dtype(values, self.dtype, dtype)
      dup_with(data: PixelData.pack(values, dtype), channels: channels, dtype: dtype)
    end

    def resize(new_width, new_height, filter: :mitchell, edge: :clamp)
      validate_resize!(new_width, new_height, filter, edge)
      return self if new_width == width && new_height == height

      Resampler.resize(self, new_width, new_height, filter: filter, edge: edge)
    end

    def resize_to_fit(maximum)
      raise FormatError, "maximum dimension must be a positive integer" unless maximum.is_a?(Integer) && maximum.positive?

      scale = [maximum.to_f / width, maximum.to_f / height, 1.0].min
      resize([(width * scale).round, 1].max, [(height * scale).round, 1].max)
    end

    def to_linear
      ColorTransform.linearize(self)
    end

    def to_srgb
      ColorTransform.delinearize(self)
    end

    def premultiply
      transform_alpha(:premultiply)
    end

    def unpremultiply
      transform_alpha(:unpremultiply)
    end

    def mipmaps(fast: false)
      levels = [self]
      levels << next_mipmap(levels.last, fast: fast) until levels.last.width == 1 && levels.last.height == 1
      levels
    end

    private

    def next_mipmap(source, fast:)
      target_width = [source.width / 2, 1].max
      target_height = [source.height / 2, 1].max
      if fast && source.color_space == :srgb
        encoded = source.dup_with(color_space: :unknown).resize(target_width, target_height, filter: :box)
        return encoded.dup_with(color_space: :srgb)
      end
      return source.resize(target_width, target_height, filter: :box) if source.color_space != :srgb

      linear = source.to_linear.resize(target_width, target_height, filter: :box)
      ColorTransform.delinearize(linear, dtype: source.dtype)
    end

    def transform_alpha(operation)
      unless [2, 4].include?(channels)
        raise FormatError, "#{operation} requires an image with 2 or 4 channels"
      end
      return self if (operation == :premultiply) == premultiplied?

      values = PixelData.unpack(data, dtype)
      maximum = PixelData::MAX_VALUES.fetch(dtype).to_f
      (width * height).times do |pixel|
        offset = pixel * channels
        alpha = values[offset + channels - 1].to_f / maximum
        (channels - 1).times do |channel|
          value = operation == :premultiply ? values[offset + channel] * alpha : divide_alpha(values[offset + channel], alpha)
          values[offset + channel] = PixelData.cast(value, dtype)
        end
      end
      dup_with(data: PixelData.pack(values, dtype), premultiplied: operation == :premultiply)
    end

    def divide_alpha(value, alpha)
      alpha.zero? ? 0.0 : value / alpha
    end

    def validate_conversion!(target_channels, target_dtype)
      raise FormatError, "channels must be between 1 and 4" unless target_channels.is_a?(Integer) && target_channels.between?(1, 4)
      return if Image::DTYPE_SIZES.key?(target_dtype)

      raise FormatError, "unsupported dtype #{target_dtype.inspect}"
    end

    def validate_resize!(target_width, target_height, filter, edge)
      unless target_width.is_a?(Integer) && target_width.positive? && target_height.is_a?(Integer) && target_height.positive?
        raise FormatError, "resize dimensions must be positive integers"
      end
      raise FormatError, "unsupported resize filter #{filter.inspect}" unless FILTERS.include?(filter)
      raise FormatError, "unsupported edge mode #{edge.inspect}" unless EDGES.include?(edge)
    end
  end

  Image.include(ImageTransformations)
end
