# frozen_string_literal: true

module Texel
  class Image
    DTYPE_SIZES = { u8: 1, u16: 2, f32: 4 }.freeze
    COLOR_SPACES = %i[srgb linear unknown].freeze
    DUPLICABLE_TAGS = %i[width height channels dtype color_space premultiplied].freeze

    attr_reader :width, :height, :channels, :dtype, :color_space, :data, :premultiplied

    def initialize(width:, height:, channels:, dtype:, color_space:, data:, premultiplied: false)
      validate_dimensions!(width, height)
      validate_channels!(channels)
      validate_dtype!(dtype)
      validate_color_space!(color_space)

      @width = width
      @height = height
      @channels = channels
      @dtype = dtype
      @color_space = color_space
      source = String(data)
      @data = if source.encoding == Encoding::BINARY && source.frozen?
                source
              else
                source.dup.force_encoding(Encoding::BINARY).freeze
              end
      @premultiplied = !!premultiplied
      validate_data_size!
    end

    def bytesize_per_pixel
      channels * DTYPE_SIZES.fetch(dtype)
    end

    def row_bytes
      width * bytesize_per_pixel
    end

    def pixel(x, y)
      unless x.is_a?(Integer) && y.is_a?(Integer) && x.between?(0, width - 1) && y.between?(0, height - 1)
        raise IndexError, "pixel coordinates (#{x}, #{y}) are outside #{width}x#{height} image"
      end

      byte_offset = ((y * width) + x) * bytesize_per_pixel
      bytes = data.byteslice(byte_offset, bytesize_per_pixel)
      PixelData.unpack(bytes, dtype)
    end

    def dup_with(data: nil, **tags)
      unknown_tags = tags.keys - DUPLICABLE_TAGS
      raise ArgumentError, "unknown image tags: #{unknown_tags.join(", ")}" unless unknown_tags.empty?

      self.class.new(
        width: tags.fetch(:width, width),
        height: tags.fetch(:height, height),
        channels: tags.fetch(:channels, channels),
        dtype: tags.fetch(:dtype, dtype),
        color_space: tags.fetch(:color_space, color_space),
        data: data || self.data,
        premultiplied: tags.fetch(:premultiplied, premultiplied)
      )
    end

    def premultiplied?
      premultiplied
    end

    def premultiplied=(value)
      @premultiplied = !!value
    end

    private

    def validate_dimensions!(image_width, image_height)
      return if image_width.is_a?(Integer) && image_width.positive? && image_height.is_a?(Integer) && image_height.positive?

      raise FormatError, "image dimensions must be positive integers"
    end

    def validate_channels!(image_channels)
      return if image_channels.is_a?(Integer) && image_channels.between?(1, 4)

      raise FormatError, "channels must be between 1 and 4"
    end

    def validate_dtype!(image_dtype)
      return if DTYPE_SIZES.key?(image_dtype)

      raise FormatError, "unsupported dtype #{image_dtype.inspect}; expected :u8, :u16, or :f32"
    end

    def validate_color_space!(space)
      return if COLOR_SPACES.include?(space)

      raise FormatError, "unsupported color space #{space.inspect}"
    end

    def validate_data_size!
      expected = width * height * bytesize_per_pixel
      return if data.bytesize == expected

      raise FormatError, "pixel data is #{data.bytesize} bytes; expected #{expected} bytes"
    end
  end
end
