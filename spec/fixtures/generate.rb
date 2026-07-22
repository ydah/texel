# frozen_string_literal: true

require "fileutils"
require "tmpdir"
require "zlib"
require_relative "../../lib/texel"

FIXTURE_DIRECTORY = File.expand_path(__dir__)
RGBA_PIXELS = [
  255, 0, 0, 255, 0, 255, 0, 255,
  0, 0, 255, 255, 255, 255, 255, 255
].freeze
RGB_PIXELS = RGBA_PIXELS.each_slice(4).flat_map { |red, green, blue, _alpha| [red, green, blue] }.freeze
PNG16_PIXELS = {
  1 => [0, 21_845, 43_690, 65_535],
  2 => [0, 65_535, 21_845, 43_690, 43_690, 21_845, 65_535, 0],
  3 => [65_535, 0, 0, 0, 65_535, 0, 0, 0, 65_535, 65_535, 65_535, 65_535],
  4 => [
    65_535, 0, 0, 65_535, 0, 65_535, 0, 43_690,
    0, 0, 65_535, 21_845, 65_535, 65_535, 65_535, 0
  ]
}.freeze

def png_chunk(type, data)
  [data.bytesize].pack("N") + type + data + [Zlib.crc32(type + data)].pack("N")
end

def write_png16(path, channels)
  color_type = { 1 => 0, 2 => 4, 3 => 2, 4 => 6 }.fetch(channels)
  scanlines = PNG16_PIXELS.fetch(channels).each_slice(2 * channels).map do |row|
    "\0".b + row.pack("n*")
  end.join
  header = [2, 2, 16, color_type, 0, 0, 0].pack("N2C5")
  bytes = "\x89PNG\r\n\x1a\n".b + png_chunk("IHDR".b, header) +
    png_chunk("IDAT".b, Zlib.deflate(scanlines)) + png_chunk("IEND".b, "".b)
  File.binwrite(path, bytes)
end

abort "build the native extension before generating fixtures" unless Texel::Native.available?

FileUtils.mkdir_p(FIXTURE_DIRECTORY)
image = Texel::Image.new(
  width: 2,
  height: 2,
  channels: 4,
  dtype: :u8,
  color_space: :srgb,
  data: RGBA_PIXELS.pack("C*")
)

%i[png jpg bmp tga qoi].each do |format|
  options = format == :jpg ? { quality: 100 } : {}
  Texel.save(image, File.join(FIXTURE_DIRECTORY, "rgb8.#{format}"), **options)
end

linear = image.convert(channels: 3, dtype: :f32).dup_with(color_space: :linear)
Texel.save(linear, File.join(FIXTURE_DIRECTORY, "rgb32f.hdr"))

%w[gray graya rgb rgba].each_with_index do |name, index|
  write_png16(File.join(FIXTURE_DIRECTORY, "#{name}16.png"), index + 1)
end

magick = ENV.fetch("MAGICK", "magick")
Dir.mktmpdir("texel-fixtures") do |directory|
  source = File.join(directory, "rgb8.ppm")
  File.binwrite(source, "P6\n2 2\n255\n".b + RGB_PIXELS.pack("C*"))
  system(magick, source, File.join(FIXTURE_DIRECTORY, "rgb8.gif"), exception: true)
  system(magick, source, File.join(FIXTURE_DIRECTORY, "rgb8.psd"), exception: true)
end
