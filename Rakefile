# frozen_string_literal: true

require "bundler/gem_tasks"
require "rake/clean"
require "rspec/core/rake_task"
require "rbconfig"

EXTENSION_DIRECTORY = File.expand_path("ext/texel", __dir__)
EXTENSION_FILE = File.join(EXTENSION_DIRECTORY, "texel_native.#{RbConfig::CONFIG.fetch("DLEXT")}")

task :compile do
  next if ENV["TEXEL_DISABLE_NATIVE"] == "1"

  Dir.chdir(EXTENSION_DIRECTORY) do
    sh RbConfig.ruby, "extconf.rb"
    sh ENV.fetch("MAKE", "make")
  end
end

RSpec::Core::RakeTask.new(:spec)
task spec: :compile

desc "Regenerate the minimal image codec fixtures"
task fixtures: :compile do
  sh RbConfig.ruby, File.expand_path("spec/fixtures/generate.rb", __dir__)
end

CLEAN.include(
  File.join(EXTENSION_DIRECTORY, "Makefile"),
  File.join(EXTENSION_DIRECTORY, "*.o"),
  EXTENSION_FILE,
  File.join(EXTENSION_DIRECTORY, "mkmf.log")
)

task default: :spec
