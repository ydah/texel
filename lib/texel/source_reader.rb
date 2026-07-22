# frozen_string_literal: true

module Texel
  module SourceReader
    Source = Data.define(:bytes, :extension)

    module_function

    def read(source)
      return read_path(source) if path?(source)
      return read_io(source) if source.respond_to?(:read)
      return Source.new(bytes: source.b.dup.freeze, extension: nil) if source.is_a?(String)

      raise FormatError, "source must be a file path, binary String, or readable IO"
    end

    def extension_for_path(path)
      value = path.respond_to?(:to_path) ? path.to_path : path
      File.extname(value).delete_prefix(".").downcase.then { |extension| extension unless extension.empty? }
    end

    def path?(source)
      source.respond_to?(:to_path) || (source.is_a?(String) && File.file?(source))
    rescue ArgumentError
      false
    end
    private_class_method :path?

    def read_path(source)
      path = source.respond_to?(:to_path) ? source.to_path : source
      Source.new(bytes: File.binread(path).freeze, extension: extension_for_path(path))
    rescue SystemCallError => e
      raise FormatError, "could not read #{path}: #{e.message}"
    end
    private_class_method :read_path

    def read_io(io)
      bytes = io.read
      raise FormatError, "IO#read must return a String" unless bytes.is_a?(String)

      Source.new(bytes: bytes.b.dup.freeze, extension: io.respond_to?(:path) ? extension_for_path(io.path) : nil)
    end
    private_class_method :read_io
  end
end
