# frozen_string_literal: true

RSpec.describe "codec fixtures" do
  FIXTURE_DIRECTORY = File.expand_path("../fixtures", __dir__)
  EXPECTED_RGB = [
    [255, 0, 0], [0, 255, 0],
    [0, 0, 255], [255, 255, 255]
  ].freeze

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

  it "loads 16-bit PNG without reducing precision" do
    image = Texel.load(File.join(FIXTURE_DIRECTORY, "rgb16.png"), channels: 3)

    expect(image.dtype).to eq(:u16)
    expect(image.pixel(0, 0)).to eq([65_535, 0, 0])
    expect(image.pixel(1, 1)).to eq([65_535, 65_535, 65_535])
  end
end
