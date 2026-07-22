# frozen_string_literal: true

module Texel
  module HalfFloat
    module_function

    def pack(f32_data)
      return Native.pack_f16(f32_data) if Native.available?

      f32_data.unpack("e*").map { |value| bits(value) }.pack("S<*").b
    rescue Native::OperationError => e
      raise FormatError, "f16 conversion failed: #{e.message}"
    end

    def bits(value)
      input = [value].pack("e").unpack1("L<")
      sign = (input >> 16) & 0x8000
      exponent = (input >> 23) & 0xff
      mantissa = input & 0x7fffff
      return sign | (mantissa.zero? ? 0x7c00 : 0x7e00) if exponent == 0xff

      half_exponent = exponent - 127 + 15
      return sign | 0x7c00 if half_exponent >= 31
      return subnormal_bits(sign, mantissa, half_exponent) if half_exponent <= 0

      normal_bits(sign, mantissa, half_exponent)
    end

    def subnormal_bits(sign, mantissa, exponent)
      return sign if exponent < -10

      mantissa |= 0x800000
      shift = 14 - exponent
      half_mantissa = mantissa >> shift
      remainder = mantissa & ((1 << shift) - 1)
      halfway = 1 << (shift - 1)
      half_mantissa += 1 if remainder > halfway || (remainder == halfway && half_mantissa.odd?)
      sign | half_mantissa
    end
    private_class_method :subnormal_bits

    def normal_bits(sign, mantissa, exponent)
      half_mantissa = mantissa >> 13
      remainder = mantissa & 0x1fff
      if remainder > 0x1000 || (remainder == 0x1000 && half_mantissa.odd?)
        half_mantissa += 1
        if half_mantissa == 0x400
          half_mantissa = 0
          exponent += 1
          return sign | 0x7c00 if exponent >= 31
        end
      end
      sign | (exponent << 10) | half_mantissa
    end
    private_class_method :normal_bits
  end
end
