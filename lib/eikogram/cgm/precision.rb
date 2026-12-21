# frozen_string_literal: true

module Eikogram
  module Cgm
    # The bit widths and the real forms that ISO/IEC 8632-1 defines for the
    # numeric parameter types of the binary encoding.
    module Precision
      # The widths that the integer, index, colour and name precisions admit.
      BIT_WIDTHS = [8, 16, 24, 32].freeze

      # The total widths that a real precision may occupy.
      REAL_WIDTHS = [32, 64].freeze

      module_function

      # True when a precision element declares a width that the standard
      # admits for integers, indices, colours and names.
      def integer?(bits)
        BIT_WIDTHS.include?(bits)
      end

      # The form of a real number, which is either fixed-point or floating-point
      # and which occupies a whole number of octets.
      class Real
        attr_reader :form, :whole_bits, :fraction_bits, :exponent_bits,
                    :mantissa_bits

        def self.fixed(whole_bits, fraction_bits)
          new(form: :fixed, whole_bits: whole_bits,
              fraction_bits: fraction_bits)
        end

        def self.floating(exponent_bits, mantissa_bits)
          new(form: :floating, exponent_bits: exponent_bits,
              mantissa_bits: mantissa_bits)
        end

        def initialize(form:, whole_bits: 0, fraction_bits: 0, exponent_bits: 0,
  mantissa_bits: 0)
          @form = form
          @whole_bits = whole_bits
          @fraction_bits = fraction_bits
          @exponent_bits = exponent_bits
          @mantissa_bits = mantissa_bits
        end

        # The total number of bits that one real number occupies.
        def bits
          return whole_bits + fraction_bits if fixed?

          1 + exponent_bits + mantissa_bits
        end

        def bytes
          bits / 8
        end

        def fixed?
          form == :fixed
        end

        # A declared real precision is admissible when the total width is one of
        # the widths that the standard admits, and when a fixed-point form keeps
        # both of its fields on octet boundaries.
        def valid?
          return false unless Precision::REAL_WIDTHS.include?(bits)
          return true unless fixed?

          (whole_bits % 8).zero? && (fraction_bits % 8).zero?
        end
      end
    end
  end
end
