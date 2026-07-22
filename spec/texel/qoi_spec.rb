# frozen_string_literal: true

RSpec.describe Texel::Codecs::Qoi do
  let(:pixels) do
    [
      255, 0, 0, 255,
      255, 0, 0, 255,
      0, 255, 0, 128,
      0, 0, 255, 255
    ]
  end

  let(:image) do
    Texel::Image.new(
      width: 4,
      height: 1,
      channels: 4,
      dtype: :u8,
      color_space: :srgb,
      data: pixels.pack("C*")
    )
  end

  it "decodes a minimal independently constructed QOI stream" do
    bytes = "qoif".b + [1, 1].pack("N2") + [3, 0].pack("C2") +
      "\xfe\xff\0\0".b + "\0\0\0\0\0\0\0\1".b

    decoded = described_class.decode(bytes)
    expect(decoded.pixel(0, 0)).to eq([255, 0, 0])
  end

  it "round-trips RGB and RGBA pixels losslessly" do
    [3, 4].each do |channels|
      source = image.convert(channels: channels)
      encoded = described_class.encode(source, :qoi)
      decoded = described_class.decode(encoded)

      expect(decoded.data).to eq(source.data)
      expect(decoded.channels).to eq(channels)
    end
  end

  it "preserves the linear color-space tag" do
    encoded = described_class.encode(image.dup_with(color_space: :linear), :qoi)

    expect(described_class.decode(encoded).color_space).to eq(:linear)
  end

  it "supports requested channel and dtype conversions while decoding" do
    decoded = described_class.decode(described_class.encode(image), channels: 3, dtype: :f32)

    expect(decoded.channels).to eq(3)
    expect(decoded.dtype).to eq(:f32)
    expect(decoded.pixel(0, 0)).to eq([1.0, 0.0, 0.0])
  end

  it "rejects truncated and malformed input" do
    expect { described_class.decode("qoif".b) }.to raise_error(Texel::DecodeError)
    expect { described_class.decode(described_class.encode(image).byteslice(0...-1)) }
      .to raise_error(Texel::DecodeError, /end marker/)
  end

  it "rejects runs beyond the declared pixels and trailing data" do
    oversized_run = "qoif".b + [1, 1].pack("N2") + [3, 0].pack("C2") +
      "\xfd".b + described_class::END_MARKER

    expect { described_class.decode(oversized_run) }.to raise_error(Texel::DecodeError, /run exceeds/)
    expect { described_class.decode(described_class.encode(image) + "trailing".b) }
      .to raise_error(Texel::DecodeError, /unexpected data/)
  end
end
