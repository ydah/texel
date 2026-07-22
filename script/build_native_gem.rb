# frozen_string_literal: true

require "fileutils"
require "optparse"
require "rubygems/package"
require "tmpdir"

options = { native_dir: "native", output: "pkg" }
OptionParser.new do |parser|
  parser.on("--platform PLATFORM") { |value| options[:platform] = value }
  parser.on("--native-dir DIRECTORY") { |value| options[:native_dir] = value }
  parser.on("--output DIRECTORY") { |value| options[:output] = value }
end.parse!
abort "--platform is required" unless options[:platform]

root = File.expand_path("..", __dir__)
native_dir = File.expand_path(options[:native_dir], root)
output = File.expand_path(options[:output], root)
abis = ENV.fetch("TEXEL_RUBY_ABIS", "3.2 3.3 3.4 4.0").split
native_files = abis.to_h do |abi|
  matches = Dir[File.join(native_dir, abi, "texel_native.{bundle,so,dll}")]
  abort "expected one native extension for Ruby #{abi}, found #{matches.length}" unless matches.one?

  [matches.first, File.join("lib", "texel", abi, File.basename(matches.first))]
end

spec = Gem::Specification.load(File.join(root, "texel.gemspec"))
abort "could not load texel.gemspec" unless spec

spec.platform = Gem::Platform.new(options[:platform])
spec.extensions = []
spec.required_ruby_version = Gem::Requirement.new(">= 3.2.0", "< 4.1")
spec.metadata["texel_native_abis"] = abis.join(",")
spec.files.reject! { |relative| relative.start_with?("ext/") }
spec.files += native_files.values

FileUtils.mkdir_p(output)
Dir.mktmpdir("texel-native-gem") do |stage|
  spec.files.each do |relative|
    source = native_files.key(relative) || File.join(root, relative)
    abort "gem file not found: #{source}" unless File.file?(source)

    destination = File.join(stage, relative)
    FileUtils.mkdir_p(File.dirname(destination))
    FileUtils.cp(source, destination)
  end

  Dir.chdir(stage) do
    built = Gem::Package.build(spec)
    FileUtils.mv(built, output)
    puts File.join(output, built)
  end
end
