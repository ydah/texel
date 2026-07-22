# frozen_string_literal: true

module Texel
  module Registry
    Entry = Data.define(:format, :magic, :codec, :extensions, :required_gem)

    @entries = {}

    class << self
      def register(format, magic:, codec:, extensions: [format.to_s], required_gem: nil)
        normalized = format.to_sym
        @entries[normalized] = Entry.new(
          format: normalized,
          magic: magic,
          codec: codec,
          extensions: Array(extensions).map { |extension| extension.to_s.downcase }.freeze,
          required_gem: required_gem
        ).freeze
      end

      def fetch(format)
        @entries[format.to_sym]
      end

      def formats
        @entries.keys.freeze
      end

      def detect(bytes, extension: nil)
        detected = @entries.values.find { |entry| magic_matches?(entry.magic, bytes) }
        return detected.format if detected

        by_extension(extension)&.format
      end

      def codec_for!(format, operation:)
        entry = fetch(format)
        raise FormatError, "unsupported image format #{format.inspect}" unless entry
        if entry.required_gem && !entry.codec
          raise MissingCodecError, "#{entry.format.to_s.upcase} requires the #{entry.required_gem} gem"
        end
        unless entry.codec&.public_send("can_#{operation}?", entry.format)
          raise MissingCodecError, "#{entry.format.to_s.upcase} #{operation} support is unavailable"
        end

        entry.codec
      end

      private

      def magic_matches?(magic, bytes)
        return false unless magic
        return magic.call(bytes) if magic.respond_to?(:call)

        Array(magic).any? { |signature| bytes.start_with?(signature.b) }
      end

      def by_extension(extension)
        return unless extension

        normalized = extension.to_s.delete_prefix(".").downcase
        @entries.values.find { |entry| entry.extensions.include?(normalized) }
      end
    end
  end
end
