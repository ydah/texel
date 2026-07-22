# frozen_string_literal: true

require "texel/gl"

RSpec.describe Texel::GL do
  def image(channels:, dtype:, color_space: :linear)
    size = Texel::Image::DTYPE_SIZES.fetch(dtype)
    Texel::Image.new(
      width: 1,
      height: 1,
      channels: channels,
      dtype: dtype,
      color_space: color_space,
      data: "\0".b * (channels * size)
    )
  end

  it "returns an OpenGL upload tuple for normalized integer data" do
    expect(described_class.format(image(channels: 2, dtype: :u16))).to eq(
      Texel::GL::Format.new(internal_format: :rg16, format: :rg, type: :unsigned_short)
    )
  end

  it "uses sRGB internal formats for RGB and RGBA u8 images" do
    expect(described_class.format(image(channels: 3, dtype: :u8, color_space: :srgb)).internal_format).to eq(:srgb8)
    expect(described_class.format(image(channels: 4, dtype: :u8, color_space: :srgb)).internal_format).to eq(:srgb8_alpha8)
  end

  it "returns floating-point formats for f32 data" do
    expect(described_class.format(image(channels: 4, dtype: :f32))).to eq(
      Texel::GL::Format.new(internal_format: :rgba32f, format: :rgba, type: :float)
    )
  end
end
