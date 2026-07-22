# frozen_string_literal: true

require "stringio"
require "tempfile"

RSpec.describe Texel do
  let(:image) do
    Texel::Image.new(
      width: 2,
      height: 1,
      channels: 4,
      dtype: :u8,
      color_space: :srgb,
      data: [255, 0, 0, 255, 0, 128, 255, 64].pack("C*")
    )
  end

  it "has a version number" do
    expect(Texel::VERSION).not_to be_nil
  end

  it "loads binary strings and readable IO objects" do
    encoded = described_class.encode(image, :qoi)

    expect(encoded).to be_frozen
    expect(encoded.encoding).to eq(Encoding::BINARY)
    expect(described_class.load(encoded).data).to eq(image.data)
    expect(described_class.load(StringIO.new(encoded)).data).to eq(image.data)
  end

  it "reports image metadata without changing the IO payload" do
    encoded = described_class.encode(image, :qoi)

    expect(described_class.info(encoded)).to eq(Texel::Info.new(width: 2, height: 1, channels: 4, format: :qoi))
  end

  it "reuses immutable encoded input storage" do
    encoded = described_class.encode(image, :qoi)

    expect(Texel::SourceReader.read(encoded).bytes).to equal(encoded)
  end

  it "writes encoded images to paths and IO objects" do
    Tempfile.create(["texel", ".qoi"]) do |file|
      expect(described_class.save(image, file.path)).to eq(file.path)
      expect(described_class.load(file.path).data).to eq(image.data)
    end

    output = StringIO.new("".b)
    expect(described_class.save(image, output, format: :qoi)).to equal(output)
    expect(described_class.load(output.string).data).to eq(image.data)
  end

  it "loads multiple images concurrently and preserves input order" do
    red = image.dup_with(data: [255, 0, 0, 255, 255, 0, 0, 255].pack("C*"))
    blue = image.dup_with(data: [0, 0, 255, 255, 0, 0, 255, 255].pack("C*"))

    Tempfile.create(["red", ".qoi"]) do |red_file|
      Tempfile.create(["blue", ".qoi"]) do |blue_file|
        described_class.save(red, red_file.path)
        described_class.save(blue, blue_file.path)
        loaded = described_class.load_all([blue_file.path, red_file.path], threads: 2)
        expect(loaded.map(&:data)).to eq([blue.data, red.data])
      end
    end
  end

  it "gives an actionable error for extension codecs" do
    bytes = "\xabKTX 20\xbb\r\n\x1a\n".b + ("\0" * 32)

    expect { described_class.load(bytes) }
      .to raise_error(Texel::MissingCodecError, "KTX2 requires the texel-ktx gem")
  end

  it "rejects unknown data" do
    expect { described_class.load("not an image".b) }.to raise_error(Texel::FormatError, "unknown image format")
  end
end
