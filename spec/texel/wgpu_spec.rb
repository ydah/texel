# frozen_string_literal: true

require "texel/wgpu"

RSpec.describe Texel::WGPU do
  class FakeDevice
    attr_reader :descriptor

    def create_texture(**descriptor)
      @descriptor = descriptor
      Object.new
    end
  end

  class FakeQueue
    attr_reader :writes

    def initialize
      @writes = []
    end

    def write_texture(**descriptor)
      writes << descriptor
    end
  end

  def image(width: 1, height: 1, channels: 4, dtype: :u8, color_space: :srgb, data: nil)
    component = { u8: [255].pack("C"), f32: [1.0].pack("e") }.fetch(dtype)
    Texel::Image.new(
      width: width,
      height: height,
      channels: channels,
      dtype: dtype,
      color_space: color_space,
      data: data || component * (width * height * channels)
    )
  end

  it "infers WebGPU formats without silently expanding RGB" do
    expect(described_class.infer_format(image)).to eq(:rgba8_unorm_srgb)
    expect(described_class.infer_format(image(channels: 1))).to eq(:r8_unorm)
    expect(described_class.infer_format(image(channels: 2))).to eq(:rg8_unorm)
    expect(described_class.infer_format(image(dtype: :f32, color_space: :linear))).to eq(:rgba16_float)
    expect { described_class.infer_format(image(channels: 3)) }
      .to raise_error(Texel::FormatError, /convert to 4 channels/)
  end

  it "aligns every u8 RGBA row width from 1 through 300" do
    (1..300).each do |width|
      padded, bytes_per_row = described_class.pad_rows(image(width: width))
      expected = ((width * 4 + 255) / 256) * 256

      expect(bytes_per_row).to eq(expected)
      expect(padded.bytesize).to eq(expected)
      expect(padded.byteslice(0, width * 4)).to eq("\xff".b * (width * 4))
    end
  end

  it "pads each row independently" do
    source = image(width: 65, height: 2)
    padded, bytes_per_row = described_class.pad_rows(source)

    expect(bytes_per_row).to eq(512)
    expect(padded.bytesize).to eq(1024)
    expect(padded.byteslice(0, source.row_bytes)).to eq(source.data.byteslice(0, source.row_bytes))
    expect(padded.byteslice(512, source.row_bytes)).to eq(source.data.byteslice(source.row_bytes, source.row_bytes))
    expect(padded.byteslice(source.row_bytes, 512 - source.row_bytes)).to eq("\0".b * (512 - source.row_bytes))
  end

  it "packs f32 transfer data to IEEE 754 half precision" do
    source = image(
      channels: 4,
      dtype: :f32,
      color_space: :linear,
      data: [1.0, 0.5, -2.0, Float::INFINITY].pack("e*")
    )
    padded, bytes_per_row = described_class.pad_rows(source)

    expect(bytes_per_row).to eq(256)
    expect(padded.byteslice(0, 8).unpack("S<4")).to eq([0x3c00, 0x3800, 0xc000, 0x7c00])
  end

  it "creates and uploads every mip level" do
    device = FakeDevice.new
    queue = FakeQueue.new
    source = image(width: 4, height: 4)

    texture = described_class.upload(source, device: device, queue: queue, label: "albedo")

    expect(texture).not_to be_nil
    expect(device.descriptor).to include(
      label: "albedo",
      format: :rgba8_unorm_srgb,
      mip_level_count: 3,
      usage: %i[texture_binding copy_dst]
    )
    expect(queue.writes.map { |write| write.dig(:destination, :mip_level) }).to eq([0, 1, 2])
    expect(queue.writes.map { |write| write.dig(:size, :width) }).to eq([4, 2, 1])
    expect(queue.writes).to all(satisfy { |write| (write.dig(:data_layout, :bytes_per_row) % 256).zero? })
  end

  it "accepts design-style format aliases and always adds copy_dst usage" do
    device = FakeDevice.new
    queue = FakeQueue.new

    described_class.upload(
      image, device: device, queue: queue, mips: false,
      format: :rgba8unorm_srgb, usage: :texture_binding
    )

    expect(device.descriptor[:format]).to eq(:rgba8_unorm_srgb)
    expect(device.descriptor[:usage]).to eq(%i[texture_binding copy_dst])
    expect(queue.writes.length).to eq(1)
  end

  it "accepts design-style 32-bit float format aliases" do
    source = image(channels: 1, dtype: :f32, color_space: :linear)
    padded, bytes_per_row = described_class.pad_rows(source, format: :r32float)

    expect(padded.byteslice(0, 4)).to eq(source.data)
    expect(bytes_per_row).to eq(256)
  end
end
