# frozen_string_literal: true

require "rbconfig"
require "tmpdir"

path = File.expand_path(ARGV.fetch(0))
gems = File.directory?(path) ? Dir[File.join(path, "*.gem")] : [path]
abort "expected one gem, found #{gems.length}" unless gems.one? && File.file?(gems.first)

Dir.mktmpdir("texel-gem-install") do |install_dir|
  system(
    Gem.ruby, "-S", "gem", "install", gems.first, "--install-dir", install_dir, "--no-document",
    exception: true
  )

  program = <<~'RUBY'
    require "texel"
    abort "native extension is unavailable: #{Texel::Native.load_error}" unless Texel::Native.available?
    image = Texel::Image.new(
      width: 1, height: 1, channels: 4, dtype: :u8, color_space: :srgb,
      data: "\xff\0\0\xff".b
    )
    decoded = Texel.load(Texel.encode(image, :png))
    abort "PNG round-trip failed" unless decoded.data == image.data
  RUBY
  env = { "GEM_HOME" => install_dir, "GEM_PATH" => install_dir }
  Dir.chdir(Dir.tmpdir) { system(env, RbConfig.ruby, "-e", program, exception: true) }
end

puts "verified #{gems.first} with Ruby #{RUBY_VERSION}"
