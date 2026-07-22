# frozen_string_literal: true

RSpec.describe "stb native codec" do
  before do
    skip "native extension is unavailable" unless Texel::Native.available?
  end

  let(:rgba) do
    pixels = Array.new(8 * 8 * 4)
    8.times do |y|
      8.times do |x|
        offset = ((y * 8) + x) * 4
        pixels[offset, 4] = [x * 32, y * 32, (x + y) * 16, 255]
      end
    end
    Texel::Image.new(
      width: 8,
      height: 8,
      channels: 4,
      dtype: :u8,
      color_space: :srgb,
      data: pixels.pack("C*")
    )
  end

  def patterned_image(channels)
    values = Array.new(7 * 5 * channels) { |index| ((index * 47) + 11) & 0xff }
    Texel::Image.new(
      width: 7,
      height: 5,
      channels: channels,
      dtype: :u8,
      color_space: :srgb,
      data: values.pack("C*")
    )
  end

  {
    png: [1, 2, 3, 4],
    bmp: [1, 2, 3, 4],
    tga: [1, 2, 3, 4]
  }.each do |format, channel_counts|
    channel_counts.each do |channels|
      it "round-trips #{format.to_s.upcase} with #{channels} channels" do
        source = patterned_image(channels)
        decoded = Texel.load(Texel.encode(source, format), channels: channels)

        expect(decoded.data).to eq(source.data)
      end
    end
  end

  it "decodes an independently produced PNG with known pixels" do
    encoded =
      "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII="
        .unpack1("m0")

    expect(Texel.info(encoded)).to eq(Texel::Info.new(width: 1, height: 1, channels: 2, format: :png))
    expect(Texel.load(encoded).pixel(0, 0)).to eq([0, 255])
  end

  it "decodes LDR data to normalized f32 without changing its sRGB encoding" do
    value = Texel::Image.new(
      width: 1,
      height: 1,
      channels: 1,
      dtype: :u8,
      color_space: :srgb,
      data: [128].pack("C")
    )

    decoded = Texel.load(Texel.encode(value, :png), dtype: :f32)
    expect(decoded.pixel(0, 0).first).to be_within(1e-6).of(128.0 / 255)
    expect(decoded.color_space).to eq(:srgb)
  end

  it "encodes JPEG above the required PSNR threshold" do
    decoded = Texel.load(Texel.encode(rgba, :jpg, quality: 100), channels: 3)
    source = rgba.convert(channels: 3).data.unpack("C*")
    target = decoded.data.unpack("C*")
    mean_squared_error = source.zip(target).sum { |left, right| (left - right)**2 }.to_f / source.length
    psnr = 10 * Math.log10((255**2) / mean_squared_error)

    expect(psnr).to be > 40
  end

  it "validates JPEG quality at the public boundary" do
    expect { Texel.encode(rgba, :jpg, quality: 101) }
      .to raise_error(Texel::FormatError, /between 1 and 100/)
  end

  it "round-trips linear HDR pixels" do
    image = Texel::Image.new(
      width: 2,
      height: 1,
      channels: 3,
      dtype: :f32,
      color_space: :linear,
      data: [1.0, 0.5, 0.25, 4.0, 2.0, 1.0].pack("e*")
    )

    decoded = Texel.load(Texel.encode(image, :hdr))
    expect(decoded.dtype).to eq(:f32)
    expect(decoded.color_space).to eq(:linear)
    decoded.data.unpack("e*").zip(image.data.unpack("e*")).each do |actual, expected|
      expect(actual).to be_within(0.02).of(expected)
    end
  end

  it "round-trips grayscale HDR pixels" do
    image = Texel::Image.new(
      width: 4,
      height: 1,
      channels: 1,
      dtype: :f32,
      color_space: :linear,
      data: [0.25, 0.5, 1.0, 2.0].pack("e*")
    )

    decoded = Texel.load(Texel.encode(image, :hdr), channels: 1)
    expect(decoded.data.unpack("e*")).to eq(image.data.unpack("e*"))
  end

  it "drops HDR alpha without changing color channels" do
    gray_alpha = Texel::Image.new(
      width: 2,
      height: 1,
      channels: 2,
      dtype: :f32,
      color_space: :linear,
      data: [0.5, 0.0, 1.0, 0.25].pack("e*")
    )
    rgba = Texel::Image.new(
      width: 1,
      height: 1,
      channels: 4,
      dtype: :f32,
      color_space: :linear,
      data: [1.0, 0.5, 0.25, 0.0].pack("e*")
    )

    expect(Texel.load(Texel.encode(gray_alpha, :hdr), channels: 1).data.unpack("e*")).to eq([0.5, 1.0])
    expect(Texel.load(Texel.encode(rgba, :hdr), channels: 3).data.unpack("e*")).to eq([1.0, 0.5, 0.25])
  end

  it "quantizes requested integer HDR output from linear values" do
    image = Texel::Image.new(
      width: 4,
      height: 1,
      channels: 1,
      dtype: :f32,
      color_space: :linear,
      data: [0.25, 0.5, 1.0, 2.0].pack("e*")
    )

    expect(Texel.load(Texel.encode(image, :hdr), channels: 1, dtype: :u8).data.bytes)
      .to eq([64, 128, 255, 255])
  end

  it "resizes u8, u16, and f32 constant images without changing their values" do
    values = {
      u8: [127].pack("C"),
      u16: [32_768].pack("S<"),
      f32: [0.5].pack("e")
    }

    values.each do |dtype, pixel|
      image = Texel::Image.new(
        width: 4,
        height: 4,
        channels: 1,
        dtype: dtype,
        color_space: :linear,
        data: pixel * 16
      )
      resized = image.resize(3, 2)
      tolerance = dtype == :f32 ? 1e-6 : 1
      expect(resized.pixel(0, 0).first).to be_within(tolerance).of(image.pixel(0, 0).first)
    end
  end

  it "supports every documented resize filter" do
    %i[box triangle cubic mitchell lanczos].each do |filter|
      resized = rgba.resize(5, 3, filter: filter)
      expect([resized.width, resized.height, resized.channels]).to eq([5, 3, 4])
    end
  end

  it "preserves average luminance within one percent while downsampling" do
    width = 63
    height = 47
    values = height.times.flat_map do |y|
      width.times.map { |x| (x.to_f / (width - 1) * 0.6) + (y.to_f / (height - 1) * 0.4) }
    end
    image = Texel::Image.new(
      width: width,
      height: height,
      channels: 1,
      dtype: :f32,
      color_space: :linear,
      data: values.pack("e*")
    )

    resized_values = image.resize(17, 13, filter: :lanczos).data.unpack("e*")
    relative_error = (resized_values.sum.fdiv(resized_values.length) - values.sum.fdiv(values.length)).abs /
      values.sum.fdiv(values.length)
    expect(relative_error).to be < 0.01
  end

  it "resizes u16 sRGB data in linear space" do
    image = Texel::Image.new(
      width: 2,
      height: 1,
      channels: 1,
      dtype: :u16,
      color_space: :srgb,
      data: [0, 65_535].pack("S<*")
    )

    expect(image.resize(1, 1, filter: :box).pixel(0, 0).first).to be_within(8).of(48_192)
  end

  it "wraps invalid native data in a decode error" do
    corrupted = "\x89PNG\r\n\x1a\n".b + ("\0" * 32)

    expect { Texel.load(corrupted) }.to raise_error(Texel::DecodeError, /PNG/)
  end
end
