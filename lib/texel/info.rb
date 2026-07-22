# frozen_string_literal: true

module Texel
  Info = Data.define(:width, :height, :channels, :format) do
    def initialize(width:, height:, channels:, format:)
      super
      freeze
    end
  end
end
