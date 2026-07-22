# frozen_string_literal: true

require "fileutils"
require "rbconfig"

destination = File.expand_path(ARGV.fetch(0))
ruby_abi = RUBY_VERSION.split(".").first(2).join(".")
extension = File.expand_path("../ext/texel/texel_native.#{RbConfig::CONFIG.fetch("DLEXT")}", __dir__)

abort "native extension not found: #{extension}" unless File.file?(extension)

staged = File.join(destination, ruby_abi, File.basename(extension))
FileUtils.mkdir_p(File.dirname(staged))
FileUtils.cp(extension, staged)
puts staged
