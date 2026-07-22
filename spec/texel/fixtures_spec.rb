# frozen_string_literal: true

RSpec.describe "codec fixtures" do
  FIXTURE_DIRECTORY = File.expand_path("../fixtures", __dir__)
  EXPECTED_RGB = [
    [255, 0, 0], [0, 255, 0],
    [0, 0, 255], [255, 255, 255]
  ].freeze
  EXPECTED_PNG16 = {
    "gray16.png" => [0, 21_845, 43_690, 65_535],
    "graya16.png" => [0, 65_535, 21_845, 43_690, 43_690, 21_845, 65_535, 0],
    "rgb16.png" => [65_535, 0, 0, 0, 65_535, 0, 0, 0, 65_535, 65_535, 65_535, 65_535],
    "rgba16.png" => [
      65_535, 0, 0, 65_535, 0, 65_535, 0, 43_690,
      0, 0, 65_535, 21_845, 65_535, 65_535, 65_535, 0
    ]
  }.freeze

  before do
    skip "native extension is unavailable" unless Texel::Native.available?
  end

  %i[png jpg bmp tga gif psd qoi hdr].each do |format|
    it "detects and decodes the #{format.to_s.upcase} fixture" do
      path = Dir[File.join(FIXTURE_DIRECTORY, "*.#{format}")].first
      image = Texel.load(path, channels: 3)

      expect(Texel.info(path).format).to eq(format == :jpg ? :jpg : format)
      expect([image.width, image.height, image.channels]).to eq([2, 2, 3])
    end
  end

  it "preserves known pixels in lossless fixtures" do
    %w[rgb8.png rgb8.bmp rgb8.tga rgb8.gif rgb8.psd rgb8.qoi].each do |name|
      image = Texel.load(File.join(FIXTURE_DIRECTORY, name), channels: 3)
      expect(4.times.map { |index| image.pixel(index % 2, index / 2) }).to eq(EXPECTED_RGB)
    end
  end

  it "loads every PNG channel layout at 16-bit precision" do
    EXPECTED_PNG16.each_with_index do |(name, expected), index|
      channels = index + 1
      path = File.join(FIXTURE_DIRECTORY, name)
      image = Texel.load(path)

      expect(Texel.info(path).channels).to eq(channels)
      expect(image.dtype).to eq(:u16)
      expect(image.channels).to eq(channels)
      expect(image.data.unpack("S<*")).to eq(expected)
    end
  end
end
