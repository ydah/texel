# frozen_string_literal: true

require "fileutils"
require "tmpdir"
require_relative "../../lib/texel"

FIXTURE_DIRECTORY = File.expand_path(__dir__)
RGBA_PIXELS = [
  255, 0, 0, 255, 0, 255, 0, 255,
  0, 0, 255, 255, 255, 255, 255, 255
].freeze
RGB_PIXELS = RGBA_PIXELS.each_slice(4).flat_map { |red, green, blue, _alpha| [red, green, blue] }.freeze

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

magick = ENV.fetch("MAGICK", "magick")
Dir.mktmpdir("texel-fixtures") do |directory|
  source = File.join(directory, "rgb8.ppm")
  File.binwrite(source, "P6\n2 2\n255\n".b + RGB_PIXELS.pack("C*"))
  system(magick, source, "-depth", "16", "-define", "png:bit-depth=16", "-define", "png:color-type=2",
         File.join(FIXTURE_DIRECTORY, "rgb16.png"), exception: true)
  system(magick, source, File.join(FIXTURE_DIRECTORY, "rgb8.gif"), exception: true)
  system(magick, source, File.join(FIXTURE_DIRECTORY, "rgb8.psd"), exception: true)
end
