# frozen_string_literal: true

module Texel
  module SourceReader
    Source = Data.define(:bytes, :extension)

    module_function

    def read(source)
      return read_path(source) if path?(source)
      return read_io(source) if source.respond_to?(:read)
      return Source.new(bytes: immutable_binary(source), extension: nil) if source.is_a?(String)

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

      Source.new(bytes: immutable_binary(bytes), extension: io.respond_to?(:path) ? extension_for_path(io.path) : nil)
    end
    private_class_method :read_io

    def immutable_binary(bytes)
      return bytes if bytes.encoding == Encoding::BINARY && bytes.frozen?

      bytes.dup.force_encoding(Encoding::BINARY).freeze
    end
    private_class_method :immutable_binary
  end
end
