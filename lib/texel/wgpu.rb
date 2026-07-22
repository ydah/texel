# frozen_string_literal: true

require_relative "../texel"
require_relative "half_float"

module Texel
  module WGPU
    ALIGNMENT = 256
    FORMAT_ALIASES = {
      r8unorm: :r8_unorm,
      rg8unorm: :rg8_unorm,
      rgba8unorm: :rgba8_unorm,
      rgba8unorm_srgb: :rgba8_unorm_srgb,
      r16float: :r16_float,
      rg16float: :rg16_float,
      rgba16float: :rgba16_float,
      r32float: :r32_float,
      rg32float: :rg32_float,
      rgba32float: :rgba32_float
    }.freeze
    FORMAT_INFO = {
      r8_unorm: { channels: 1, dtype: :u8, transfer: :u8 },
      rg8_unorm: { channels: 2, dtype: :u8, transfer: :u8 },
      rgba8_unorm: { channels: 4, dtype: :u8, transfer: :u8 },
      rgba8_unorm_srgb: { channels: 4, dtype: :u8, transfer: :u8 },
      r16_float: { channels: 1, dtype: :f32, transfer: :f16 },
      rg16_float: { channels: 2, dtype: :f32, transfer: :f16 },
      rgba16_float: { channels: 4, dtype: :f32, transfer: :f16 },
      r32_float: { channels: 1, dtype: :f32, transfer: :f32 },
      rg32_float: { channels: 2, dtype: :f32, transfer: :f32 },
      rgba32_float: { channels: 4, dtype: :f32, transfer: :f32 }
    }.freeze

    module_function

    def upload(image, device:, queue:, usage: %i[texture_binding copy_dst], mips: true, format: nil, label: nil)
      validate_image!(image)
      texture_format = normalize_format(format || infer_format(image))
      levels = mips ? image.mipmaps : [image]
      texture = device.create_texture(
        label: label,
        size: extent(image),
        format: texture_format,
        usage: normalize_usage(usage),
        mip_level_count: levels.length
      )

      levels.each_with_index do |level, mip_level|
        data, bytes_per_row = pad_rows(level, format: texture_format)
        queue.write_texture(
          destination: { texture: texture, mip_level: mip_level, origin: { x: 0, y: 0, z: 0 } },
          data: data,
          data_layout: { offset: 0, bytes_per_row: bytes_per_row, rows_per_image: level.height },
          size: extent(level)
        )
      end
      texture
    end

    def infer_format(image)
      validate_image!(image)
      if image.channels == 3
        raise FormatError, "3-channel images are unsupported by WebGPU; convert to 4 channels first"
      end

      case [image.dtype, image.channels, image.color_space]
      in [:u8, 4, :srgb] then :rgba8_unorm_srgb
      in [:u8, 4, _] then :rgba8_unorm
      in [:u8, 1, _] then :r8_unorm
      in [:u8, 2, _] then :rg8_unorm
      in [:f32, 4, _] then :rgba16_float
      in [:f32, 1, _] then :r16_float
      in [:f32, 2, _] then :rg16_float
      else
        raise FormatError, "WebGPU upload does not support #{image.dtype} images with #{image.channels} channels"
      end
    end

    def pad_rows(image, format: nil)
      texture_format = normalize_format(format || infer_format(image))
      info = validate_format!(image, texture_format)
      transfer_data = transfer_data(image, info.fetch(:transfer))
      component_size = { u8: 1, f16: 2, f32: 4 }.fetch(info.fetch(:transfer))
      row_bytes = image.width * image.channels * component_size
      bytes_per_row = align(row_bytes)
      return [transfer_data.freeze, bytes_per_row] if row_bytes == bytes_per_row

      padding = "\0".b * (bytes_per_row - row_bytes)
      padded = String.new(capacity: bytes_per_row * image.height, encoding: Encoding::BINARY)
      image.height.times do |row|
        padded << transfer_data.byteslice(row * row_bytes, row_bytes) << padding
      end
      [padded.freeze, bytes_per_row]
    end

    def align(byte_count)
      ((byte_count + ALIGNMENT - 1) / ALIGNMENT) * ALIGNMENT
    end

    def extent(image)
      { width: image.width, height: image.height, depth_or_array_layers: 1 }
    end
    private_class_method :extent

    def transfer_data(image, transfer)
      transfer == :f16 ? HalfFloat.pack(image.data) : image.data
    end
    private_class_method :transfer_data

    def validate_format!(image, format)
      info = FORMAT_INFO[format]
      raise FormatError, "unsupported WebGPU texture format #{format.inspect}" unless info
      return info if image.channels == info.fetch(:channels) && image.dtype == info.fetch(:dtype)

      expected = "#{info.fetch(:dtype)}/#{info.fetch(:channels)}ch"
      raise FormatError, "#{format} requires #{expected} pixels, got #{image.dtype}/#{image.channels}ch"
    end
    private_class_method :validate_format!

    def normalize_format(format)
      symbol = format.to_sym
      FORMAT_ALIASES.fetch(symbol, symbol)
    end
    private_class_method :normalize_format

    def normalize_usage(usage)
      values = usage.is_a?(Array) ? usage.dup : [usage]
      values << :copy_dst unless values.include?(:copy_dst)
      values.freeze
    end
    private_class_method :normalize_usage

    def validate_image!(image)
      raise FormatError, "expected a Texel::Image" unless image.is_a?(Image)
    end
    private_class_method :validate_image!
  end
end
