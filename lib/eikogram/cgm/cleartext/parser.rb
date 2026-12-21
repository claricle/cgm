# frozen_string_literal: true

module Eikogram
  module Cgm
    module ClearText
      # Parses clear-text metafile octets into the typed document model. Every
      # element is decoded with the precision state in force at that element
      # into its canonical binary parameter list, and the common binary
      # decoder then derives the same typed parameters as the binary path.
      class Parser
        def initialize(octets)
          @bytes = octets.b
        end

        def parse
          lexer = Lexer.new(@bytes)
          raw_elements = lexer.group(lexer.lex)
          state = State.defaults
          elements = raw_elements.map do |raw|
            parse_raw_element(raw, state)
          end
          Document.new(elements: elements, errors: [], encoding: :clear_text)
        end

        private

        def parse_raw_element(raw, state)
          spec = Catalogue.resolve(raw.element_class, raw.identifier)
          if spec.equal?(Catalogue::UNTYPED)
            raise ClearTextError.build(:unknown_element, raw.name_offset,
                                       name: raw.name)
          end
          cursor = ParamCursor.new(raw.tokens, raw.name, raw.name_offset)
          params, effect = ElementParser.new(raw, spec, cursor, state).parse
          cursor.finish
          typed = Binary::Decoder.decode(spec, params, state)
          apply_effect_or_raise(state, effect, raw)
          build_element(raw, spec, params, typed)
        end

        def apply_effect_or_raise(state, effect, raw)
          return if effect.nil? || Effects.apply?(state, effect)

          raise ClearTextError.build(
            :wrong_parameters, raw.name_offset,
            element: raw.name,
            detail: "the element's state transition was rejected"
          )
        end

        def build_element(raw, spec, params, typed)
          parameters, decode_error = typed_element(spec, params, typed,
                                                   raw.name_offset)
          Element.new(
            element_class: raw.element_class, identifier: raw.identifier,
            name: spec.name, parameters: parameters, octets: params,
            wire: Binary::Framer.encode(raw.element_class, raw.identifier,
                                        params),
            offset: raw.name_offset, decode_error: decode_error
          )
        end

        def typed_element(spec, params, typed, offset)
          return [typed, nil] if typed

          error = BadLength.new(
            "the parameter list of #{spec.name} does not match its data types",
            offset: offset,
          )
          [Parameters::Raw.new(octets: params), error]
        end

        # A cursor over the parameter tokens of one element.
        class ParamCursor
          attr_reader :tokens

          def initialize(tokens, element, element_offset)
            @tokens = tokens
            @pos = 0
            @element = element
            @element_offset = element_offset
          end

          def remaining
            [@tokens.size - @pos, 0].max
          end

          def empty?
            @pos >= @tokens.size
          end

          def peek
            @tokens[@pos]
          end

          def next_token(_what)
            token = @tokens[@pos]
            if token.nil?
              raise ClearTextError.build(:missing_parameter,
                                         @element_offset, element: @element)
            end
            @pos += 1
            token
          end

          def offset
            peek ? peek.offset : @element_offset
          end

          def finish
            token = peek
            return unless token

            raise ClearTextError.build(:too_many_parameters, token.offset,
                                       element: @element)
          end

          def wrong(offset, detail)
            raise ClearTextError.build(:wrong_parameters, offset,
                                       element: @element, detail: detail)
          end

          def int(what)
            token = next_token(what)
            case token.kind
            when :number then integer_token(token)
            when :word
              wrong(token.offset,
                    "expected a number for #{what}, found #{token.value}")
            else
              wrong(token.offset, "expected a number for #{what}")
            end
          end

          def integer_token(token)
            value = Numbers.parse_integer_literal(token.value)
            if value.nil?
              raise ClearTextError.build(:invalid_number, token.offset,
                                         text: token.value)
            end
            [value, token.offset]
          end

          def real(what)
            token = next_token(what)
            unless token.kind == :number
              wrong(token.offset, "expected a real number for #{what}")
            end
            value = Numbers.parse_real_literal(token.value)
            if value.nil?
              raise ClearTextError.build(:invalid_number, token.offset,
                                         text: token.value)
            end
            [value, token.offset]
          end

          def string(what)
            token = next_token(what)
            unless token.kind == :string
              wrong(token.offset, "expected a quoted string for #{what}")
            end
            [token.value, token.offset]
          end

          def enum_value(vocabulary, what)
            token = next_token(what)
            case token.kind
            when :word then enum_word(vocabulary, token)
            when :number then integer_token(token)
            else wrong(token.offset, "expected a #{what} value")
            end
          end

          def enum_word(vocabulary, token)
            value = Names.vocabulary_value(vocabulary, token.value)
            if value.nil?
              raise ClearTextError.build(
                :unknown_enum_value, token.offset,
                vocabulary: Names.vocabulary_label(vocabulary),
                value: token.value
              )
            end
            [value, token.offset]
          end
        end
      end
    end
  end
end
