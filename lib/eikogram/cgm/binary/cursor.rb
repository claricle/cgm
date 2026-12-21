# frozen_string_literal: true

module Eikogram
  module Cgm
    module Binary
      # A byte cursor over one parameter list. The reads follow the numeric
      # data types of ISO/IEC 8632-1: a signed integer in two's complement with
      # the width that the current precision declares, a real number in the
      # fixed-point or floating-point form that the current precision declares,
      # and a string with the short or the long count that ISO/IEC 8632-3
      # defines. A read that runs past the end of the list returns nil.
      class Cursor
        # The short form of a string count is one octet below this value; the
        # value itself introduces the long form.
        LONG_STRING = 255

        # The high bit of a long string count marks another count word.
        LONG_STRING_END = 0x8000

        # The low bits of a long string count hold the octet count.
        LONG_STRING_COUNT = 0x7FFF

        def initialize(octets)
          @octets = octets
          @position = 0
        end

        def empty?
          @position >= @octets.bytesize
        end

        # The octets that have not been read, with the cursor moved to the end.
        def read_rest
          rest = @octets.byteslice(@position,
                                   @octets.bytesize - @position) || "".b
          @position = @octets.bytesize
          rest
        end

        def read_unsigned(bits)
          length = bits / 8
          return nil if @position + length > @octets.bytesize

          value = 0
          @octets.byteslice(@position, length).each_byte do |octet|
            value = (value << 8) | octet
          end
          @position += length
          value
        end

        def read_signed(bits)
          value = read_unsigned(bits)
          return nil if value.nil?

          value >= (1 << (bits - 1)) ? value - (1 << bits) : value
        end

        def read_real(precision)
          return read_fixed(precision) if precision.fixed?

          read_floating(precision)
        end

        # The short form of a string carries a one-octet count. The long form
        # begins with the octet 255 and continues with 16-bit count words, in
        # which the high bit announces a further word.
        def read_string
          length = read_unsigned(8)
          return nil if length.nil?
          return take(length) if length < LONG_STRING

          read_long_string
        end

        private

        def read_fixed(precision)
          whole = read_signed(precision.whole_bits)
          fraction = whole && read_unsigned(precision.fraction_bits)
          return nil unless fraction

          whole + Rational(fraction, 1 << precision.fraction_bits)
        end

        def read_floating(precision)
          bits = read_unsigned(precision.bits)
          return nil unless bits

          sign, exponent, fraction = floating_fields(bits, precision)
          floating_value(sign, exponent, fraction, precision)
        end

        def floating_fields(bits, precision)
          mantissa_bits = precision.mantissa_bits
          exponent_mask = (1 << precision.exponent_bits) - 1
          sign = (bits >> (precision.bits - 1)) & 1
          exponent = (bits >> mantissa_bits) & exponent_mask
          [sign, exponent, bits & ((1 << mantissa_bits) - 1)]
        end

        # The standard leaves no subnormal encoding, so a zero exponent means
        # zero. The largest exponent value is reserved.
        def floating_value(sign, exponent, fraction, precision)
          return nil if exponent == (1 << precision.exponent_bits) - 1
          return 0 if exponent.zero?

          value = scaled_mantissa(exponent, fraction, precision)
          sign.zero? ? value : -value
        end

        def scaled_mantissa(exponent, fraction, precision)
          bias = (1 << (precision.exponent_bits - 1)) - 1
          mantissa = 1 + Rational(fraction, 1 << precision.mantissa_bits)
          mantissa * (2**(exponent - bias))
        end

        def read_long_string
          octets = +"".b
          loop do
            word = read_unsigned(16)
            return nil if word.nil?

            part = take(word & LONG_STRING_COUNT)
            return nil if part.nil?

            octets << part
            break if word.nobits?(LONG_STRING_END)
          end
          octets
        end

        def take(length)
          return "".b if length.zero?
          return nil if @position + length > @octets.bytesize

          octets = @octets.byteslice(@position, length)
          @position += length
          octets
        end
      end
    end
  end
end
