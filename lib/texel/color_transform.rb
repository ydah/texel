# frozen_string_literal: true

module Texel
  module ColorTransform
    SRGB_TO_LINEAR_LUT = Array.new(256) do |index|
      channel = index / 255.0
      channel <= 0.04045 ? channel / 12.92 : ((channel + 0.055) / 1.055)**2.4
    end.freeze
    LINEAR_TO_SRGB_LUT = Array.new(4096) do |index|
      channel = index / 4095.0
      channel <= 0.0031308 ? 12.92 * channel : (1.055 * (channel**(1.0 / 2.4))) - 0.055
    end.freeze

    module_function

    def linearize(image)
      validate_color_space!(image, :srgb, :linear)
      return image.convert(dtype: :f32).dup_with(color_space: :linear) if image.color_space == :linear

      source = PixelData.unpack(image.data, image.dtype)
      result = source.each_with_index.map do |value, index|
        normalized = PixelData.normalize(value, image.dtype)
        alpha_channel?(index, image.channels) ? normalized : srgb_to_linear(normalized, image.dtype, value)
      end
      image.dup_with(data: PixelData.pack(result, :f32), dtype: :f32, color_space: :linear)
    end

    def delinearize(image, dtype: :u8)
      validate_color_space!(image, :linear, :srgb)
      return image.convert(dtype: dtype).dup_with(color_space: :srgb) if image.color_space == :srgb

      source = PixelData.unpack(image.data, image.dtype)
      result = source.each_with_index.map do |value, index|
        normalized = PixelData.normalize(value, image.dtype)
        converted = alpha_channel?(index, image.channels) ? normalized : linear_to_srgb(normalized)
        PixelData.denormalize(converted, dtype)
      end
      image.dup_with(data: PixelData.pack(result, dtype), dtype: dtype, color_space: :srgb)
    end

    def srgb_to_linear(channel, dtype = :f32, raw_value = nil)
      return SRGB_TO_LINEAR_LUT.fetch(raw_value) if dtype == :u8 && raw_value

      channel <= 0.04045 ? channel / 12.92 : ((channel + 0.055) / 1.055)**2.4
    end

    def linear_to_srgb(channel)
      LINEAR_TO_SRGB_LUT.fetch((channel.clamp(0.0, 1.0) * 4095).round)
    end

    def alpha_channel?(flat_index, channels)
      (channels == 2 || channels == 4) && (flat_index % channels == channels - 1)
    end
    private_class_method :alpha_channel?

    def validate_color_space!(image, source, destination)
      return if [source, destination].include?(image.color_space)

      raise FormatError, "cannot convert #{image.color_space.inspect} pixels from #{source} to #{destination}"
    end
    private_class_method :validate_color_space!
  end
end
