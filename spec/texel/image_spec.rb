# frozen_string_literal: true

RSpec.describe Texel::Image do
  def image(**attributes)
    defaults = {
      width: 2,
      height: 2,
      channels: 4,
      dtype: :u8,
      color_space: :srgb,
      data: [
        255, 0, 0, 255, 0, 255, 0, 128,
        0, 0, 255, 64, 255, 255, 255, 0
      ].pack("C*")
    }
    described_class.new(**defaults.merge(attributes))
  end

  it "validates and freezes tightly packed pixel data" do
    source = "\0\0\0".b
    value = image(width: 1, height: 1, channels: 3, data: source)
    source.setbyte(0, 255)

    expect(value.data).to eq("\0\0\0".b)
    expect(value.data).to be_frozen
    expect { image(width: 2, height: 1, channels: 3, data: source) }
      .to raise_error(Texel::FormatError, /expected 6 bytes/)
  end

  it "reuses immutable binary pixel storage" do
    source = "\0\0\0".b.freeze

    expect(image(width: 1, height: 1, channels: 3, data: source).data).to equal(source)
  end

  it "rejects unknown duplicate tags and keeps premultiplied boolean" do
    value = image

    expect { value.dup_with(typo: :srgb) }.to raise_error(ArgumentError, /typo/)
    value.premultiplied = "yes"
    expect(value.premultiplied).to be(true)
  end

  it "returns individual pixels with bounds checks" do
    expect(image.pixel(1, 0)).to eq([0, 255, 0, 128])
    expect { image.pixel(2, 0) }.to raise_error(IndexError)
  end

  it "flips complete rows vertically" do
    flipped = image.flip_y

    expect(flipped.pixel(0, 0)).to eq([0, 0, 255, 64])
    expect(flipped.pixel(0, 1)).to eq([255, 0, 0, 255])
  end

  it "converts channel layouts and numeric representations" do
    gray = image(width: 1, height: 1, channels: 1, data: [128].pack("C"))

    expect(gray.convert(channels: 4).pixel(0, 0)).to eq([128, 128, 128, 255])
    expect(gray.convert(dtype: :f32).pixel(0, 0).first).to be_within(1e-6).of(128.0 / 255)
    expect(image(width: 1, height: 1, data: [255, 0, 0, 255].pack("C*")).convert(channels: 1).pixel(0, 0))
      .to eq([76])
  end

  it "uses the exact sRGB transfer function without transforming alpha" do
    value = image(width: 1, height: 1, data: [128, 128, 128, 64].pack("C*"))
    linear = value.to_linear

    expect(linear.dtype).to eq(:f32)
    expect(linear.color_space).to eq(:linear)
    expect(linear.pixel(0, 0).first).to be_within(1e-6).of(0.2158605)
    expect(linear.pixel(0, 0).last).to be_within(1e-6).of(64.0 / 255)
    expect(linear.to_srgb.pixel(0, 0)).to eq([128, 128, 128, 64])
  end

  it "keeps the complete u8 sRGB lookup table within the specified error" do
    encoded = (0..255).to_a
    value = image(width: 256, height: 1, channels: 1, data: encoded.pack("C*"))
    actual = value.to_linear.data.unpack("e*")
    expected = encoded.map do |byte|
      channel = byte / 255.0
      channel <= 0.04045 ? channel / 12.92 : ((channel + 0.055) / 1.055)**2.4
    end

    expect(actual.zip(expected).map { |left, right| (left - right).abs }.max).to be < 1e-6
    expect(value.to_linear.to_srgb.data.bytes).to eq(encoded)
  end

  it "premultiplies and unpremultiplies color channels" do
    value = image(width: 1, height: 1, data: [200, 100, 50, 128].pack("C*"))
    premultiplied = value.premultiply

    expect(premultiplied.pixel(0, 0)).to eq([100, 50, 25, 128])
    expect(premultiplied).to be_premultiplied
    expect(premultiplied.unpremultiply.pixel(0, 0)).to eq([199, 100, 50, 128])
  end

  it "resizes to fit without enlarging the image" do
    value = image

    expect(value.resize_to_fit(1).then { |resized| [resized.width, resized.height] }).to eq([1, 1])
    expect(value.resize_to_fit(8)).to equal(value)
  end

  it "generates a complete mip chain" do
    value = image(width: 4, height: 2, data: ([255, 0, 0, 255] * 8).pack("C*"))

    expect(value.mipmaps.map { |level| [level.width, level.height] }).to eq([[4, 2], [2, 1], [1, 1]])
  end

  it "generates sRGB mipmaps in linear space unless fast mode is requested" do
    value = image(
      width: 2,
      height: 1,
      channels: 1,
      data: [0, 255].pack("C*")
    )

    expect(value.mipmaps.last.pixel(0, 0).first).to be_within(1).of(188)
    expect(value.mipmaps(fast: true).last.pixel(0, 0).first).to be_within(1).of(128)
  end
end
