# frozen_string_literal: true

require_relative "lib/texel/version"

Gem::Specification.new do |spec|
  spec.name = "texel"
  spec.version = Texel::VERSION
  spec.authors = ["Yudai Takada"]
  spec.email = ["t.yudai92@gmail.com"]

  spec.summary = "Texture-oriented image decoding, conversion, and GPU upload"
  spec.description = <<~DESCRIPTION.strip
    Texel provides a compact immutable image container, stb-based codecs, QOI,
    color and channel conversion, mipmap generation, and GPU upload helpers.
  DESCRIPTION
  spec.homepage = "https://github.com/ydah/texel"
  spec.license = "MIT"
  spec.required_ruby_version = ">= 3.2.0"
  spec.metadata["source_code_uri"] = spec.homepage
  spec.metadata["changelog_uri"] = "#{spec.homepage}/releases"
  spec.metadata["rubygems_mfa_required"] = "true"

  gemspec = File.basename(__FILE__)
  spec.files = IO.popen(%w[git ls-files -z], chdir: __dir__, err: IO::NULL) do |ls|
    ls.readlines("\x0", chomp: true).reject do |f|
      (f == gemspec) ||
        f.start_with?(*%w[bin/ Gemfile .gitignore .rspec spec/ .github/ script/])
    end
  end
  spec.bindir = "exe"
  spec.executables = spec.files.grep(%r{\Aexe/}) { |f| File.basename(f) }
  spec.require_paths = ["lib"]
  spec.extensions = ["ext/texel/extconf.rb"]
end
