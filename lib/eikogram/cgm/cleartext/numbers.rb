# frozen_string_literal: true

module Eikogram
  module Cgm
    module ClearText
      # Number and precision machinery shared by the clear-text parser and
      # serializer, mirroring the binary encoding's switchable widths.
      # rubocop:disable-next Metrics/ModuleLength
      module Numbers
        # The signed integer range of the reference implementation's i128.
        I128_MIN = -(1 << 127)
        I128_MAX = (1 << 127) - 1

        # The short form of a string count is one octet below this value.
        LONG_STRING = 255

        # The high bit of a long string count marks another count word.
        LONG_STRING_END = 0x8000

        # The low bits of a long string count hold the octet count.
        LONG_STRING_COUNT = 0x7FFF

        # The widths that a floating-point real precision admits.
        VALID_REAL_WIDTHS = [32, 64].freeze

        # How the cells of a CELL ARRAY or PATTERN TABLE are represented.
        CellSpec = Data.define(:mode, :bits) do
          def self.from_local(state, local, offset)
            bits = local_bits(state, local, offset)
            if bits.nil? || bits <= 0 || bits > 64
              raise ClearTextError.build(
                :value_out_of_range, offset,
                detail: "local colour precision yields zero-width cells"
              )
            end
            new(mode: state.colour_selection_mode, bits: bits)
          end

          def self.local_bits(state, local, offset)
            if state.colour_selection_mode == :indexed
              indexed_bits(state, local, offset)
            else
              direct_bits(state, local, offset)
            end
          end

          def self.indexed_bits(state, local, offset)
            return state.colour_index_bits if local.zero?
            return local if (1..64).cover?(local)

            raise ClearTextError.build(
              :value_out_of_range, offset,
              detail: "local colour precision #{local} is not usable"
            )
          end

          def self.direct_bits(state, local, offset)
            return state.colour_bits if local.zero?

            unless local.positive? && local <= 255
              raise ClearTextError.build(
                :value_out_of_range, offset,
                detail: "local colour precision #{local} is not usable"
              )
            end
            local >= 3 && (local % 3).zero? ? local / 3 : local
          end
        end

        module_function

        # Validate a fixed or floating real precision declaration with the
        # rules of the binary projection decoder, returning Precision::Real.
        def real_form_from_parts(form, first, second)
          return nil unless (0..255).cover?(first) && (0..255).cover?(second)

          case form
          when 0 then fixed_form(first, second)
          when 1 then floating_form(first, second)
          end
        end

        def fixed_form(whole, fraction)
          total = whole + fraction
          return nil unless [32, 64].include?(total)
          return nil unless (whole % 8).zero? && (fraction % 8).zero?

          Precision::Real.fixed(whole, fraction)
        end

        def floating_form(exponent, mantissa)
          total = 1 + exponent + mantissa
          return nil unless [32, 64].include?(total)
          return nil unless (1..63).cover?(exponent)

          Precision::Real.floating(exponent, mantissa)
        end

        # The (form, first, second) integers that the binary element carries.
        def real_form_parts(precision)
          if precision.fixed?
            [0, precision.whole_bits, precision.fraction_bits]
          else
            [1, precision.exponent_bits, precision.mantissa_bits]
          end
        end

        # The integer widths that the precision elements admit.
        def precision_bits(value)
          [8, 16, 24, 32].include?(value) ? value : nil
        end

        def push_signed(out, value, bits, offset, what)
          check_supported_bits(bits, offset)
          min = -(1 << (bits - 1))
          max = (1 << (bits - 1)) - 1
          if value < min || value > max
            raise ClearTextError.build(
              :value_out_of_range, offset,
              detail: "#{what} value #{value} does not fit in a signed " \
                      "#{bits}-bit field"
            )
          end
          out << pack_integer(value, bits / 8)
        end

        def push_unsigned(out, value, bits, offset, what)
          check_supported_bits(bits, offset)
          if value.negative? || value > (1 << bits) - 1
            raise ClearTextError.build(
              :value_out_of_range, offset,
              detail: "#{what} value #{value} does not fit in an unsigned " \
                      "#{bits}-bit field"
            )
          end
          out << pack_integer(value, bits / 8)
        end

        def check_supported_bits(bits, offset)
          return if bits.positive? && bits <= 64 && (bits % 8).zero?

          raise ClearTextError.build(:unsupported_precision, offset,
                                     value: bits)
        end

        def pack_integer(value, count)
          Array.new(count) do |index|
            (value >> (8 * (count - 1 - index))) & 0xFF
          end.pack("C*")
        end

        def push_string(out, bytes)
          bytes = bytes.b
          if bytes.bytesize < LONG_STRING
            out << [bytes.bytesize].pack("C") << bytes
            return
          end
          out << [LONG_STRING].pack("C")
          out << long_string_chunks(bytes)
        end

        def long_string_chunks(bytes)
          chunks = byte_chunks(bytes)
          chunks.each_with_index.map do |chunk, index|
            last = index == chunks.size - 1
            word = last ? chunk.bytesize : LONG_STRING_END | chunk.bytesize
            [word].pack("n") + chunk
          end.join
        end

        def byte_chunks(bytes)
          chunks = []
          offset = 0
          while offset < bytes.bytesize
            chunks << bytes.byteslice(offset, LONG_STRING_COUNT)
            offset += LONG_STRING_COUNT
          end
          chunks
        end

        # Encode a real value in the binary encoding's current real form.
        def push_real(out, value, precision, offset, what)
          unless value.finite?
            raise ClearTextError.build(
              :value_out_of_range, offset,
              detail: "#{what} value is not finite"
            )
          end
          if precision.fixed?
            push_fixed_real(out, value, precision, offset, what)
          else
            push_floating_real(out, value, precision, offset, what)
          end
        end

        def push_fixed_real(out, value, precision, offset, what)
          denom = 1 << precision.fraction_bits
          scaled = value * denom.to_f
          if !scaled.finite? || scaled.abs > (1 << 120).to_f
            raise ClearTextError.build(
              :value_out_of_range, offset,
              detail: "#{what} value #{value} does not fit the fixed real form"
            )
          end
          total = scaled.round
          whole_part = total.div(denom)
          fraction_part = total % denom
          push_signed(out, whole_part, precision.whole_bits, offset, what)
          push_unsigned(out, fraction_part, precision.fraction_bits, offset,
                        what)
        end

        def push_floating_real(out, value, precision, offset, what)
          exponent = precision.exponent_bits
          mantissa = precision.mantissa_bits
          total_bits = 1 + exponent + mantissa
          unless [32, 64].include?(total_bits)
            raise ClearTextError.build(
              :value_out_of_range, offset,
              detail: "#{what} real form is not 32 or 64 bits"
            )
          end
          raw = float_bits(value, exponent, mantissa, offset, what)
          push_unsigned(out, raw, total_bits, offset, what)
        end

        def float_bits(value, exponent, mantissa, offset, what)
          return 0 if value.zero?
          return double_bits(value, offset, what) if exponent == 11 &&
            mantissa == 52

          return single_bits(value, offset, what) if exponent == 8 &&
            mantissa == 23

          generic_float_bits(value, exponent, mantissa, offset, what)
        end

        def double_bits(value, offset, what)
          raw = [value].pack("G").unpack1("Q>")
          exp_field = (raw >> 52) & 0x7FF
          if exp_field == 0x7FF || (exp_field.zero? && !value.zero?)
            raise ClearTextError.build(
              :value_out_of_range, offset,
              detail: "#{what} value #{value} cannot be encoded in IEEE double"
            )
          end
          raw
        end

        def single_bits(value, offset, what)
          packed = [value].pack("g")
          narrowed = packed.unpack1("g")
          unless narrowed.finite?
            raise ClearTextError.build(
              :value_out_of_range, offset,
              detail: "#{what} value #{value} does not fit a 32-bit float"
            )
          end
          raw = packed.unpack1("N")
          exp_field = (raw >> 23) & 0xFF
          if exp_field == 0xFF
            raise ClearTextError.build(
              :value_out_of_range, offset,
              detail: "#{what} value #{value} does not fit a 32-bit float"
            )
          end
          raw
        end

        def generic_float_bits(value, exponent_bits, mantissa_bits, offset,
what)
          abs = value.abs
          unless abs.finite? && !abs.zero?
            raise ClearTextError.build(
              :value_out_of_range, offset,
              detail: "#{what} value #{value} cannot be encoded"
            )
          end
          exponent = Math.log2(abs).floor.to_i
          scale = 2.0**mantissa_bits
          mantissa = (((abs / (2.0**exponent)) - 1.0) * scale).round
          limit = 1 << mantissa_bits
          if mantissa >= limit
            mantissa = 0
            exponent += 1
          end
          exp_field = exponent + ((1 << (exponent_bits - 1)) - 1)
          exponent_max = (1 << exponent_bits) - 1
          if exp_field <= 0 || exp_field >= exponent_max
            raise ClearTextError.build(
              :value_out_of_range, offset,
              detail: "#{what} value #{value} does not fit the floating real " \
                      "form"
            )
          end
          sign = value.negative? ? 1 : 0
          total = 1 + exponent_bits + mantissa_bits
          (sign << (total - 1)) | (exp_field << mantissa_bits) |
            (mantissa & (limit - 1))
        end

        # Parse a clear-text integer literal: decimal or based (`base#digits`).
        def parse_integer_literal(text)
          return nil if text.nil? || text.empty?

          bytes = text.b
          index = 0
          negative = false
          first = bytes.getbyte(0)
          if first == 43
            index = 1
          elsif first == 45
            negative = true
            index = 1
          end
          rest = bytes.byteslice(index, bytes.bytesize - index) || "".b
          return nil if rest.empty?

          value = parse_integer_rest(rest)
          return nil if value.nil?

          value = -value if negative
          return nil if value < I128_MIN || value > I128_MAX

          value
        end

        def parse_integer_rest(rest)
          rest.include?("#") ? parse_based_integer(rest) : parse_decimal(rest)
        end

        def parse_decimal(rest)
          return nil unless rest.match?(/\A[0-9]+\z/n)

          rest.to_i
        end

        def parse_based_integer(rest)
          base_text, digits = rest.split("#", 2)
          return nil if digits.nil? || digits.empty?
          return nil unless base_text&.match?(/\A[0-9]+\z/n)

          base = base_text.to_i
          return nil unless (2..16).cover?(base)

          total = 0
          digits.each_byte do |byte|
            digit = hex_digit(byte)
            return nil if digit.nil? || digit >= base

            total = (total * base) + digit
            return nil if total > I128_MAX
          end
          total
        end

        def hex_digit(byte)
          return byte - 48 if byte.between?(48, 57)
          return byte - 55 if byte.between?(65, 70)
          return byte - 87 if byte.between?(97, 102)

          nil
        end

        def parse_real_literal(text)
          return nil if text.nil? || text.include?("#")

          value = Float(text, exception: false)
          value if value&.finite?
        end

        # A binary cursor over one parameter list, with the error offsets of
        # the clear-text serializer.
        class BinCursor
          attr_reader :data

          def initialize(data, element_offset)
            @data = data.b
            @pos = 0
            @element_offset = element_offset
          end

          def empty?
            @pos >= @data.bytesize
          end

          def remaining_len
            [@data.bytesize - @pos, 0].max
          end

          def remaining_bytes
            @data.byteslice(@pos, remaining_len) || "".b
          end

          def consume_rest
            @pos = @data.bytesize
          end

          def element_offset
            @element_offset
          end

          def error(detail)
            ClearTextError.build(
              :malformed_binary_parameters, @element_offset, detail: detail
            )
          end

          def take(len, what)
            finish = @pos + len
            if finish > @data.bytesize
              raise error("#{what} runs past the parameter list")
            end

            slice = @data.byteslice(@pos, len)
            @pos = finish
            slice
          end

          def read_unsigned(bits, what)
            unless bits.positive? && bits <= 64 && (bits % 8).zero?
              raise ClearTextError.build(
                :unsupported_precision, @element_offset, value: bits
              )
            end
            bytes = take(bits / 8, what)
            value = 0
            bytes.each_byte { |byte| value = (value << 8) | byte }
            value
          end

          def read_signed(bits, what)
            raw = read_unsigned(bits, what)
            return raw >= (1 << 63) ? raw - (1 << 64) : raw if bits == 64

            sign_bit = 1 << (bits - 1)
            raw.nobits?(sign_bit) ? raw : raw - (1 << bits)
          end

          def read_real(precision, what)
            if precision.fixed?
              read_fixed_real(precision, what)
            else
              read_floating_real(precision, what)
            end
          end

          def read_fixed_real(precision, what)
            whole_part = read_signed(precision.whole_bits, what)
            fraction_part = read_unsigned(precision.fraction_bits, what)
            denom = 2.0**precision.fraction_bits
            whole_part.to_f + (fraction_part.to_f / denom)
          end

          def read_floating_real(precision, what)
            exponent = precision.exponent_bits
            mantissa = precision.mantissa_bits
            total = 1 + exponent + mantissa
            unless VALID_REAL_WIDTHS.include?(total)
              raise error("floating real form is not 32 or 64 bits")
            end

            raw = read_unsigned(total, what)
            sign = (raw >> (total - 1)) & 1
            exponent_mask = (1 << exponent) - 1
            exp_field = (raw >> mantissa) & exponent_mask
            if exp_field == exponent_mask
              raise error("reserved floating-point exponent")
            end
            return 0.0 if exp_field.zero?

            magnitude = floating_magnitude(raw, exp_field, exponent, mantissa)
            sign == 1 ? -magnitude : magnitude
          end

          def floating_magnitude(raw, exp_field, exponent, mantissa)
            fraction_mask = mantissa.zero? ? 0 : (1 << mantissa) - 1
            fraction = raw & fraction_mask
            exponent_value = exp_field - ((1 << (exponent - 1)) - 1)
            mantissa_value = 1.0 + (fraction.to_f / (2.0**mantissa))
            return Float::INFINITY if exponent_value > 1024
            return 0.0 if exponent_value < -1074

            mantissa_value * (2.0**exponent_value)
          end

          def read_string(what)
            length = read_unsigned(8, what)
            return take(length, what) if length < LONG_STRING

            out = +"".b
            loop do
              word = read_unsigned(16, what)
              out << take(word & LONG_STRING_COUNT, what)
              break if word.nobits?(LONG_STRING_END)
            end
            out
          end
        end

        # A most-significant-bit-first bit writer for packed cell rows.
        class BitWriter
          def initialize
            @out = +"".b
            @bit_len = 0
          end

          def align16
            remainder = @bit_len % 16
            return if remainder.zero?

            (16 - remainder).times { push_bit(false) }
          end

          def push(value, bits)
            (bits - 1).downto(0) do |shift|
              push_bit((value >> shift).anybits?(1))
            end
          end

          def finish
            remainder = @bit_len % 8
            (8 - remainder).times { push_bit(false) } unless remainder.zero?
            @out
          end

          private

          def push_bit(bit)
            byte_index = @bit_len / 8
            @out << 0 if byte_index >= @out.bytesize
            if bit
              bit_index = 7 - (@bit_len % 8)
              @out.setbyte(byte_index,
                           @out.getbyte(byte_index) | (1 << bit_index))
            end
            @bit_len += 1
          end
        end

        # A most-significant-bit-first bit reader over packed cell rows.
        class BitReader
          def initialize(data)
            @data = data.b
            @bit_pos = 0
          end

          def align16
            remainder = @bit_pos % 16
            @bit_pos += 16 - remainder unless remainder.zero?
          end

          def read(bits)
            return nil if @bit_pos + bits > @data.bytesize * 8

            value = 0
            bits.times do
              byte_index = @bit_pos / 8
              bit_index = 7 - (@bit_pos % 8)
              bit = (@data.getbyte(byte_index) >> bit_index) & 1
              value = (value << 1) | bit
              @bit_pos += 1
            end
            value
          end
        end
      end
    end
  end
end
