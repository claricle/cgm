# frozen_string_literal: true

module Eikogram
  module Cgm
    module ClearText
      # Tokenizes clear-text metafile octets (ISO/IEC 8632-4) and groups the
      # lexemes into raw elements. Case is insignificant outside strings, the
      # standard's null characters (`_` and `$`) are ignored outside strings,
      # comments are `% ... %`, a `~` line continuation is accepted, and
      # strings are enclosed in matching apostrophes or double quotes with the
      # delimiter doubled inside the string.
      # rubocop:disable-next Metrics/ClassLength
      class Lexer
        # The whitespace and control octets that separate tokens.
        FORMAT_EFFECTORS = [0x20, 0x09, 0x0d, 0x0a, 0x0b, 0x0c, 0x08,
                            0x00].freeze

        # The characters that a `~` escape inside a string may introduce.
        ESCAPABLE = [0x27, 0x22, 0x7e, 0x25, 0x2f, 0x3b].freeze

        # The standard null characters ignored outside strings.
        NULL_CHARS = [0x5f, 0x24].freeze

        # Spaces that may follow a `~` line continuation.
        CONTINUATION_SPACES = [0x20, 0x09].freeze

        # The exponent markers of a number literal.
        EXPONENT_MARKERS = [0x65, 0x45].freeze

        # The sign markers of a number literal.
        SIGN_MARKERS = [0x2b, 0x2d].freeze

        Lexeme = Data.define(:kind, :value, :offset)
        Token = Data.define(:kind, :value, :offset)

        # One grouped element: its class and identifier, its canonical
        # inventory name, the offset and end of its clear-text source span,
        # and its parameter tokens.
        RawElement = Data.define(
          :element_class, :identifier, :incremental, :name, :name_offset,
          :end_offset, :tokens
        )

        def initialize(bytes)
          @bytes = bytes.b
          @len = @bytes.bytesize
        end

        def lex
          out = []
          index = 0
          while index < @len
            index = step(out, index)
          end
          out
        end

        def group(lexemes)
          elements = []
          index = 0
          while index < lexemes.size
            name_lexeme = lexemes[index]
            unless name_lexeme.kind == :word
              raise_expected_name(name_lexeme)
            end
            name = name_lexeme.value
            name_offset = name_lexeme.offset
            index += 1
            if name == "ENDMFDEFAULTS"
              index = skip_end_mf_defaults(lexemes, index, name_offset, name)
              next
            end
            resolved = Names.lookup(name)
            spec = resolved &&
              Catalogue.resolve(resolved.element_class,
                                resolved.identifier)
            if resolved.nil? || spec.equal?(Catalogue::UNTYPED)
              raise ClearTextError.build(:unknown_element, name_offset,
                                         name: name)
            end
            tokens, terminator_end, index =
              collect_tokens(lexemes, index, spec, name, name_offset)
            elements << raw_element(resolved, spec, name_offset, terminator_end,
                                    tokens)
          end
          elements
        end

        private

        def step(out, index)
          byte = @bytes.getbyte(index)
          return index + 1 if skipped?(byte)
          return skip_comment(out, index) if byte == 0x25

          dispatch(out, index)
        end

        def skipped?(byte)
          FORMAT_EFFECTORS.include?(byte) || byte == 0x5f || byte == 0x24
        end

        def skip_comment(_out, start)
          index = start + 1
          index += 1 while index < @len && @bytes.getbyte(index) != 0x25
          if index >= @len
            raise ClearTextError.build(:unterminated_comment, start)
          end

          index + 1
        end

        def dispatch(out, index)
          byte = @bytes.getbyte(index)
          case byte
          when 0x3b, 0x2f then push_marker(out, :terminator, index)
          when 0x2c then push_marker(out, :comma, index)
          when 0x28 then push_marker(out, :lparen, index)
          when 0x29 then push_marker(out, :rparen, index)
          when 0x27, 0x22 then lex_quoted(out, index)
          when 0x2b, 0x2d, 0x2e, 0x30..0x39 then lex_numeric(out, index)
          when 0x41..0x5a, 0x61..0x7a then lex_word(out, index)
          when 0x7e then skip_continuation(index)
          else
            raise ClearTextError.build(
              :unexpected_character, index, character: character_of(byte)
            )
          end
        end

        def push_marker(out, kind, index)
          out << Lexeme.new(kind: kind, value: nil, offset: index)
          index + 1
        end

        def lex_quoted(out, index)
          string, next_index = lex_string(index)
          out << Lexeme.new(kind: :string, value: string, offset: index)
          next_index
        end

        def lex_numeric(out, index)
          text, next_index = lex_number(index)
          out << Lexeme.new(kind: :number, value: text, offset: index)
          next_index
        end

        def lex_word(out, start)
          index = start
          text = +""
          while index < @len
            byte = @bytes.getbyte(index)
            if alphanumeric?(byte)
              text << (byte.between?(97, 122) ? byte - 32 : byte)
              index += 1
            elsif NULL_CHARS.include?(byte)
              index += 1
            else
              break
            end
          end
          out << Lexeme.new(kind: :word, value: text, offset: start)
          index
        end

        def skip_continuation(start)
          index = start + 1
          index += 1 while index < @len &&
              CONTINUATION_SPACES.include?(@bytes.getbyte(index))
          if index < @len && @bytes.getbyte(index) == 0x0d
            index += 1
            index += 1 if index < @len && @bytes.getbyte(index) == 0x0a
          elsif index < @len && @bytes.getbyte(index) == 0x0a
            index += 1
          else
            raise ClearTextError.build(:unexpected_character, start,
                                       character: "~")
          end
          index
        end

        def lex_string(start)
          quote = @bytes.getbyte(start)
          index = start + 1
          out = +"".b
          loop do
            if index >= @len
              raise ClearTextError.build(:unterminated_string,
                                         start)
            end

            byte = @bytes.getbyte(index)
            if byte == quote
              if index + 1 < @len && @bytes.getbyte(index + 1) == quote
                out << quote
                index += 2
                next
              end
              return [out, index + 1]
            end
            escaped = string_escape(out, index)
            if escaped
              index = escaped
            else
              out << byte
              index += 1
            end
          end
        end

        # Consume a `~` escape at +index+, returning the index after the
        # escape, or nil when the octet is not an escape.
        def string_escape(out, index)
          byte = @bytes.getbyte(index)
          return nil unless byte == 0x7e && index + 1 < @len

          next_byte = @bytes.getbyte(index + 1)
          return index + 2 if next_byte == 0x0a
          return skip_cr_continuation(index + 1) if next_byte == 0x0d

          if ESCAPABLE.include?(next_byte)
            out << next_byte
            return index + 2
          end
          nil
        end

        def skip_cr_continuation(index)
          index += 1
          index += 1 if index < @len && @bytes.getbyte(index) == 0x0a
          index
        end

        def lex_number(start)
          index = start
          text = +""
          index = scan_sign(text, index)
          index, digits_before = scan_digits(text, index)
          if index < @len && @bytes.getbyte(index) == 0x23
            return lex_based_number(text, start, index, digits_before)
          end

          index, frac_digits = scan_fraction(text, index)
          if digits_before.zero? && frac_digits.zero?
            raise_invalid_number(start)
          end

          lex_number_exponent(text, start, index)
        end

        def lex_based_number(text, start, index, digits_before)
          raise_invalid_number(start) if digits_before.zero?

          text << "#"
          index, count = scan_hex_digits(text, index + 1)
          raise_invalid_number(start) if count.zero? || trailing_based?(index)

          [text, index]
        end

        def lex_number_exponent(text, start, index)
          if index < @len &&
              EXPONENT_MARKERS.include?(@bytes.getbyte(index))
            text << "E"
            index = scan_exponent(text, index + 1, start)
            raise_invalid_number(start) if trailing_exponent?(index)
          elsif trailing_exponent?(index)
            raise_invalid_number(start)
          end
          [text, index]
        end

        def scan_exponent(text, index, start)
          index = scan_sign(text, index)
          index, exp_digits = scan_digits(text, index)
          raise_invalid_number(start) if exp_digits.zero?

          index
        end

        def scan_sign(text, index)
          return index unless index < @len

          byte = @bytes.getbyte(index)
          return index unless SIGN_MARKERS.include?(byte)

          text << byte
          index + 1
        end

        def scan_digits(text, index)
          count = 0
          while index < @len
            byte = @bytes.getbyte(index)
            if digit?(byte)
              text << byte
              count += 1
              index += 1
            elsif NULL_CHARS.include?(byte)
              index += 1
            else
              break
            end
          end
          [index, count]
        end

        def scan_hex_digits(text, index)
          count = 0
          while index < @len
            byte = @bytes.getbyte(index)
            if hex?(byte)
              text << (byte.between?(0x61, 0x66) ? byte - 32 : byte)
              count += 1
              index += 1
            elsif NULL_CHARS.include?(byte)
              index += 1
            else
              break
            end
          end
          [index, count]
        end

        def scan_fraction(text, index)
          return [index, 0] unless index < @len && @bytes.getbyte(index) == 0x2e

          text << "."
          index, count = scan_digits(text, index + 1)
          [index, count]
        end

        def trailing_based?(index)
          return false if index >= @len

          byte = @bytes.getbyte(index)
          alphanumeric?(byte) || byte == 0x2e
        end

        def trailing_exponent?(index)
          return false if index >= @len

          byte = @bytes.getbyte(index)
          alphanumeric?(byte) || byte == 0x2e || byte == 0x23
        end

        def raise_invalid_number(start)
          length = [16, @len - start].min
          slice = @bytes.byteslice(start, length) || "".b
          text = slice.dup.force_encoding(Encoding::UTF_8).scrub
          raise ClearTextError.build(:invalid_number, start, text: text)
        end

        def alphanumeric?(byte)
          byte.between?(0x30, 0x39) || byte.between?(0x41, 0x5a) ||
            byte.between?(0x61, 0x7a)
        end

        def hex?(byte)
          byte.between?(0x30, 0x39) || byte.between?(0x41, 0x46) ||
            byte.between?(0x61, 0x66)
        end

        def digit?(byte)
          byte.between?(0x30, 0x39)
        end

        def character_of(byte)
          byte.chr(Encoding::UTF_8)
        end

        def raise_expected_name(lexeme)
          if lexeme.kind == :terminator
            character = @len.zero? ? "\x00" : ";"
            raise ClearTextError.build(:unexpected_character, lexeme.offset,
                                       character: character)
          end
          raise ClearTextError.build(
            :wrong_parameters, lexeme.offset,
            element: "element",
            detail: "an element must start with an element name"
          )
        end

        def skip_end_mf_defaults(lexemes, index, name_offset, name)
          depth = 0
          loop do
            if index >= lexemes.size
              raise ClearTextError.build(
                :missing_element_terminator, name_offset, element: name
              )
            end
            lexeme = lexemes[index]
            depth += 1 if lexeme.kind == :lparen
            depth -= 1 if lexeme.kind == :rparen
            if lexeme.kind == :terminator && depth.zero?
              return index + 1
            end

            index += 1
          end
        end

        def collect_tokens(lexemes, index, spec, name, name_offset)
          tokens = []
          depth = 0
          last_was_comma = false
          terminator_end = nil
          while index < lexemes.size
            lexeme = lexemes[index]
            if lexeme.kind == :terminator
              terminator_end = token_terminator(lexeme, spec, depth,
                                                last_was_comma)
              index += 1
              break
            end
            last_was_comma, depth, index =
              token_step(lexeme, spec, tokens, last_was_comma, depth, index)
          end
          if terminator_end.nil?
            raise ClearTextError.build(
              :missing_element_terminator, name_offset, element: name
            )
          end
          [tokens, terminator_end, index]
        end

        def token_terminator(lexeme, spec, depth, last_was_comma)
          if depth != 0
            raise ClearTextError.build(
              :wrong_parameters, lexeme.offset,
              element: spec.name,
              detail: "unbalanced parentheses in the parameter list"
            )
          end
          if last_was_comma
            raise ClearTextError.build(:omitted_parameter, lexeme.offset)
          end

          lexeme.offset + 1
        end

        def token_step(lexeme, spec, tokens, last_was_comma, depth, index)
          case lexeme.kind
          when :comma
            if last_was_comma
              raise ClearTextError.build(:omitted_parameter, lexeme.offset)
            end

            [true, depth, index + 1]
          when :lparen
            tokens << Token.new(kind: :lparen, value: nil,
                                offset: lexeme.offset)
            [false, depth + 1, index + 1]
          when :rparen
            new_depth = depth - 1
            if new_depth.negative?
              raise ClearTextError.build(
                :wrong_parameters, lexeme.offset,
                element: spec.name,
                detail: "a closing parenthesis has no opening one"
              )
            end
            tokens << Token.new(kind: :rparen, value: nil,
                                offset: lexeme.offset)
            [false, new_depth, index + 1]
          else
            tokens << Token.new(kind: lexeme.kind, value: lexeme.value,
                                offset: lexeme.offset)
            [false, depth, index + 1]
          end
        end

        def raw_element(resolved, spec, name_offset, end_offset, tokens)
          RawElement.new(
            element_class: resolved.element_class,
            identifier: resolved.identifier,
            incremental: resolved.incremental,
            name: spec.name,
            name_offset: name_offset,
            end_offset: end_offset,
            tokens: tokens,
          )
        end
      end
    end
  end
end
