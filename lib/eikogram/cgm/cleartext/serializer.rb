# frozen_string_literal: true

module Eikogram
  module Cgm
    module ClearText
      # Serializes a document to canonical clear-text octets (ISO/IEC 8632-4).
      # Every element is rendered from its canonical binary parameter octets
      # with the precision state in force at that element, one element per
      # line, terminated by a semicolon and a newline.
      class Serializer
        def initialize(document)
          @document = document
        end

        def serialize
          state = State.defaults
          out = +"".b
          @document.elements.each do |element|
            out << serialize_element(element, state)
          end
          out
        end

        private

        def serialize_element(element, state)
          spec = resolve_spec(element)
          name = canonical_name(element, spec)
          cursor = Numbers::BinCursor.new(element.octets, element.offset)
          formatter = ElementFormatter.new(element, spec, cursor, state)
          tokens, effect = formatter.format
          text = render(name, tokens)
          apply_effect_or_raise(state, effect, element)
          text
        end

        def resolve_spec(element)
          spec = Catalogue.resolve(element.element_class, element.identifier)
          return spec unless spec.equal?(Catalogue::UNTYPED)

          raise ClearTextError.build(
            :unknown_element, element.offset,
            name: generic_name(element)
          )
        end

        def canonical_name(element, spec)
          name = Names.canonical_name(element.element_class, element.identifier)
          return name if name

          raise ClearTextError.build(:unknown_element, element.offset,
                                     name: spec.name)
        end

        def generic_name(element)
          "CLASS #{element.element_class} ELEMENT #{element.identifier}"
        end

        def render(name, tokens)
          out = +"".b
          out << name
          tokens.each do |token|
            out << " "
            out << token
          end
          out << ";\n"
        end

        def apply_effect_or_raise(state, effect, element)
          return if effect.nil? || Effects.apply?(state, effect)

          raise ClearTextError.build(
            :malformed_binary_parameters, element.offset,
            detail: "the element's state transition was rejected"
          )
        end

        # Renders one element's canonical binary parameter octets into its
        # clear-text tokens. +format+ returns the tokens and the state
        # transition that the element carries out after its parameters decode.
        # rubocop:disable-next Metrics/ClassLength
        class ElementFormatter
          def initialize(element, spec, cursor, state)
            @class = element.element_class
            @id = element.identifier
            @spec = spec
            @cursor = cursor
            @state = state
            @tokens = []
            @element_offset = element.offset
          end

          def format
            effect = format_parameters
            effect = [:reset_picture] if @class.zero? && @id == 3
            ensure_consumed
            [@tokens, effect]
          end

          private

          def ensure_consumed
            return if @cursor.empty?

            raise ClearTextError.build(
              :malformed_binary_parameters, @element_offset,
              detail: "#{@cursor.remaining_len} trailing parameter octets"
            )
          end

          # The dispatch over the parameter layouts that the inventory defines.
          # rubocop:disable-next Metrics/MethodLength, Metrics/CyclomaticComplexity
          def format_parameters
            case @spec.kind
            when :empty then nil
            when :string then format_string_parameter
            when :version then format_version_parameter
            when :precision then format_precision_parameter
            when :real_precision then format_real_precision_parameter
            when :vdc_type then format_vdc_type_parameter
            when :enum then format_enum_parameter
            when :coding_announcer then format_coding_announcer_parameter
            when :scaling_mode then format_scaling_mode_parameter
            when :colour then format_colour_parameter
            when :colour_index then format_colour_index_parameter
            when :index then format_index_parameter
            when :real then format_real_parameter
            when :vdc then format_vdc_parameter
            when :line_size, :edge_size, :marker_size
              format_size_parameter
            when :point_list then format_point_list_parameter
            when :extent then format_extent_parameter
            when :circle then format_circle_parameter
            when :ellipse then format_ellipse_parameter
            when :text then format_text_parameter
            when :restricted_text then format_restricted_text_parameter
            when :font_list then format_font_list_parameter
            when :raw then format_raw_parameter
            end
          end

          # -- tokens --------------------------------------------------------

          def token_or_signed(name, value)
            name ? name.b : format_signed(value)
          end

          def format_signed(value)
            value.to_s.b
          end

          def format_unsigned(value)
            value.to_s.b
          end

          def format_real(value)
            return "0".b if value.zero?

            absolute = value.abs
            if absolute < 1e-6 || absolute >= 1e16
              scientific(value)
            elsif value == value.to_i
              value.to_i.to_s.b
            else
              value.to_s.b
            end
          end

          def scientific(value)
            mantissa, exponent = value.to_s.split(/[eE]/, 2)
            return value.to_s.b if exponent.nil?

            "#{mantissa.sub(/\.0+\z/, '')}E#{exponent.to_i}".b
          end

          def format_string(bytes)
            out = +"'".b
            bytes.b.each_byte do |byte|
              out << "'" if byte == 0x27
              out << "~" if byte == 0x7e
              out << byte
            end
            out << "'"
          end

          # -- parameter layouts ---------------------------------------------

          def format_string_parameter
            bytes = @cursor.read_string("string")
            @tokens << format_string(bytes)
            nil
          end

          def format_version_parameter
            value = @cursor.read_signed(@state.integer_bits, "version")
            @tokens << format_signed(value)
            nil
          end

          def format_precision_parameter
            value = @cursor.read_signed(@state.integer_bits, "precision")
            bits = Numbers.precision_bits(value)
            raise_unsupported_precision(value) if bits.nil?
            @tokens << format_signed(value)
            precision_effect(bits, value)
          end

          def precision_effect(bits, value)
            effects = {
              [1, 4] => :integer_precision,
              [1, 6] => :index_precision,
              [1, 7] => :colour_precision,
              [1, 13] => :name_precision,
              [3, 1] => :vdc_integer_precision,
            }
            kind = effects[[@class, @id]]
            raise_unsupported_precision(value) if kind.nil?
            [kind, bits]
          end

          def raise_unsupported_precision(value)
            raise ClearTextError.build(
              :unsupported_precision, @element_offset, value: value
            )
          end

          def format_real_precision_parameter
            form = @cursor.read_signed(@state.integer_bits,
                                       "real precision form")
            first = @cursor.read_signed(@state.integer_bits,
                                        "real precision width")
            second = @cursor.read_signed(@state.integer_bits,
                                         "real precision width")
            precision = real_precision(form, first, second)
            @tokens << (form.zero? ? "FIXED".b : "FLOATING".b)
            @tokens << format_signed(first)
            @tokens << format_signed(second)
            real_precision_effect(precision)
          end

          def real_precision(form, first, second)
            precision = Numbers.real_form_from_parts(form, first, second)
            return precision if precision

            raise ClearTextError.build(
              :malformed_binary_parameters, @element_offset,
              detail: "invalid real precision form"
            )
          end

          def real_precision_effect(precision)
            if [@class, @id] == [1, 5]
              [:real_precision, precision]
            else
              [:vdc_real_precision, precision]
            end
          end

          def format_vdc_type_parameter
            value = @cursor.read_signed(@state.integer_bits, "VDC type")
            @tokens << token_or_signed(Names.vocabulary_name(:vdc_types, value),
                                       value)
            [:vdc_type, value]
          end

          def format_enum_parameter
            value = @cursor.read_signed(@state.integer_bits,
                                        "enumerated value")
            name = Names.vocabulary_name(@spec.vocabulary, value)
            @tokens << token_or_signed(name, value)
            enum_effect(value)
          end

          def enum_effect(value)
            effects = {
              [2, 2] => :colour_selection_mode,
              [2, 3] => :line_width_spec_mode,
              [2, 4] => :marker_size_spec_mode,
              [2, 5] => :edge_width_spec_mode,
            }
            kind = effects[[@class, @id]]
            kind && [kind, value]
          end

          def format_coding_announcer_parameter
            value = @cursor.read_signed(@state.integer_bits,
                                        "coding announcer")
            @tokens << token_or_signed(
              Names.vocabulary_name(:coding_announcers, value), value
            )
            nil
          end

          def format_scaling_mode_parameter
            mode = @cursor.read_signed(@state.integer_bits, "scaling mode")
            @tokens << token_or_signed(Names.vocabulary_name(:scaling_modes,
                                                             mode), mode)
            factor = @cursor.read_real(@state.real_precision, "scale factor")
            @tokens << format_real(factor)
            nil
          end

          def format_colour_parameter
            format_colour
            nil
          end

          def format_colour_index_parameter
            value = @cursor.read_unsigned(@state.colour_index_bits,
                                          "colour index")
            @tokens << format_unsigned(value)
            nil
          end

          def format_index_parameter
            value = @cursor.read_signed(@state.index_bits, "index")
            @tokens << format_signed(value)
            nil
          end

          def format_real_parameter
            value = @cursor.read_real(@state.real_precision, "real")
            @tokens << format_real(value)
            nil
          end

          def format_vdc_parameter
            @tokens << format_vdc
            nil
          end

          def format_size_parameter
            if size_mode == :absolute
              @tokens << format_vdc
            else
              value = @cursor.read_real(@state.real_precision, "size")
              @tokens << format_real(value)
            end
            nil
          end

          def size_mode
            case @spec.kind
            when :line_size then @state.line_width_spec_mode
            when :edge_size then @state.edge_width_spec_mode
            else @state.marker_size_spec_mode
            end
          end

          def format_point_list_parameter
            @tokens << format_point until @cursor.empty?
            nil
          end

          def format_extent_parameter
            @tokens << format_point
            @tokens << format_point
            nil
          end

          def format_circle_parameter
            @tokens << format_point
            @tokens << format_vdc
            nil
          end

          def format_ellipse_parameter
            3.times { @tokens << format_point }
            nil
          end

          def format_text_parameter
            @tokens << format_point
            @tokens << flag_token(@cursor.read_signed(@state.integer_bits,
                                                      "final flag"))
            @tokens << format_string(@cursor.read_string("text string"))
            nil
          end

          def format_restricted_text_parameter
            @tokens << format_vdc
            @tokens << format_vdc
            @tokens << format_point
            @tokens << flag_token(@cursor.read_signed(@state.integer_bits,
                                                      "final flag"))
            @tokens << format_string(@cursor.read_string("text string"))
            nil
          end

          def flag_token(flag)
            case flag
            when 0 then "NOTFINAL".b
            when 1 then "FINAL".b
            else format_signed(flag)
            end
          end

          def format_font_list_parameter
            until @cursor.empty?
              @tokens << format_string(@cursor.read_string("font name"))
            end
            nil
          end

          # -- coordinates and colours ---------------------------------------

          def format_vdc
            if @state.vdc_type == :integer
              value = @cursor.read_signed(@state.vdc_integer_bits, "VDC")
              format_signed(value)
            else
              value = @cursor.read_real(@state.vdc_real_precision, "VDC")
              format_real(value)
            end
          end

          def format_point
            x = format_vdc
            y = format_vdc
            out = +"(".b
            out << x << "," << y << ")"
            out
          end

          def format_colour
            if @state.colour_selection_mode == :indexed
              @tokens << format_unsigned(
                @cursor.read_unsigned(@state.colour_index_bits, "colour index"),
              )
            else
              3.times do
                @tokens << format_unsigned(
                  @cursor.read_unsigned(@state.colour_bits, "colour component"),
                )
              end
            end
          end

          def format_colour_cell(reader, spec)
            if spec.mode == :direct
              red = read_cell(reader, spec.bits)
              green = read_cell(reader, spec.bits)
              blue = read_cell(reader, spec.bits)
              @tokens << ["(", format_unsigned(red), ",",
                          format_unsigned(green), ",", format_unsigned(blue),
                          ")"].join.b
            else
              @tokens << format_unsigned(read_cell(reader, spec.bits))
            end
          end

          def read_cell(reader, bits)
            value = reader.read(bits)
            return value unless value.nil?

            raise ClearTextError.build(
              :malformed_binary_parameters, 0,
              detail: "cell data is truncated"
            )
          end

          # -- raw element layouts -------------------------------------------

          def format_raw_parameter
            case @class
            when 0 then format_raw_delimiter
            when 1 then format_raw_metafile_descriptor
            when 2 then format_raw_picture_descriptor
            when 4 then format_raw_primitive
            when 5 then format_raw_attribute
            else format_raw_fallback
            end
            nil
          end

          def format_raw_delimiter
            case @id
            when 0, 8 then nil
            when 6, 16 then format_raw_identifier
            else format_raw_fallback
            end
          end

          def format_raw_identifier
            return if @cursor.empty?

            value = @cursor.read_signed(@state.integer_bits, "identifier")
            @tokens << format_signed(value)
          end

          def format_raw_metafile_descriptor
            case @id
            when 9 then format_raw_colour_value_extent
            when 11 then format_raw_charset_list
            else format_raw_fallback
            end
          end

          def format_raw_colour_value_extent
            6.times do
              @tokens << format_signed(
                @cursor.read_signed(@state.integer_bits, "colour value extent"),
              )
            end
          end

          def format_raw_charset_list
            until @cursor.empty?
              designator = @cursor.read_signed(@state.integer_bits,
                                               "character set designator")
              @tokens << token_or_signed(
                Names.charset_designator_name(designator), designator
              )
              tail = @cursor.read_string("character set tail")
              @tokens << format_string(tail)
            end
          end

          def format_raw_picture_descriptor
            case @id
            when 8 then format_raw_device_viewport
            when 10 then format_raw_viewport_mapping
            when 11 then format_raw_line_representation
            when 12 then format_raw_marker_representation
            else format_raw_picture_descriptor_tail
            end
          end

          def format_raw_picture_descriptor_tail
            case @id
            when 13 then format_raw_text_representation
            when 14 then format_raw_fill_representation
            when 15 then format_raw_edge_representation
            when 18 then format_pattern_table
            else format_raw_fallback
            end
          end

          def format_raw_device_viewport
            @tokens << format_point
            @tokens << format_point
          end

          def format_raw_viewport_mapping
            first = @cursor.read_signed(@state.integer_bits, "viewport mapping")
            second = @cursor.read_signed(@state.integer_bits,
                                         "viewport horizontal mapping")
            third = @cursor.read_signed(@state.integer_bits,
                                        "viewport vertical mapping")
            @tokens << token_or_signed(Names.viewport_mapping_name(first),
                                       first)
            @tokens << token_or_signed(Names.viewport_alignment_name(second),
                                       second)
            @tokens << token_or_signed(Names.viewport_vertical_name(third),
                                       third)
          end

          def format_raw_line_representation
            index = @cursor.read_signed(@state.index_bits, "bundle index")
            line_type = @cursor.read_signed(@state.index_bits, "line type")
            width = @cursor.read_real(@state.real_precision, "line width")
            @tokens << format_signed(index)
            @tokens << format_signed(line_type)
            @tokens << format_real(width)
            format_colour
          end

          def format_raw_marker_representation
            index = @cursor.read_signed(@state.index_bits, "bundle index")
            marker_type = @cursor.read_signed(@state.index_bits, "marker type")
            size = @cursor.read_real(@state.real_precision, "marker size")
            @tokens << format_signed(index)
            @tokens << format_signed(marker_type)
            @tokens << format_real(size)
            format_colour
          end

          def format_raw_text_representation
            index = @cursor.read_signed(@state.index_bits, "bundle index")
            font = @cursor.read_signed(@state.index_bits, "font index")
            precision = @cursor.read_signed(@state.index_bits, "text precision")
            spacing = @cursor.read_real(@state.real_precision,
                                        "character spacing")
            expansion = @cursor.read_real(@state.real_precision,
                                          "character expansion")
            @tokens << format_signed(index)
            @tokens << format_signed(font)
            @tokens << token_or_signed(
              Names.vocabulary_name(:text_precisions, precision), precision
            )
            @tokens << format_real(spacing)
            @tokens << format_real(expansion)
            format_colour
          end

          def format_raw_fill_representation
            index = @cursor.read_signed(@state.index_bits, "bundle index")
            style = @cursor.read_signed(@state.index_bits, "interior style")
            @tokens << format_signed(index)
            @tokens << token_or_signed(
              Names.vocabulary_name(:interior_styles, style), style
            )
            format_colour
            pattern = @cursor.read_signed(@state.index_bits, "pattern index")
            hatch = @cursor.read_signed(@state.index_bits, "hatch index")
            @tokens << format_signed(pattern)
            @tokens << format_signed(hatch)
          end

          def format_raw_edge_representation
            index = @cursor.read_signed(@state.index_bits, "bundle index")
            edge_type = @cursor.read_signed(@state.index_bits, "edge type")
            width = @cursor.read_real(@state.real_precision, "edge width")
            @tokens << format_signed(index)
            @tokens << format_signed(edge_type)
            @tokens << format_real(width)
            format_colour
          end

          def format_pattern_table
            index = @cursor.read_signed(@state.index_bits, "pattern index")
            nx = @cursor.read_signed(@state.integer_bits, "nx")
            ny = @cursor.read_signed(@state.integer_bits, "ny")
            local = @cursor.read_signed(@state.integer_bits,
                                        "local colour precision")
            @tokens << format_signed(index)
            @tokens << format_signed(nx)
            @tokens << format_signed(ny)
            @tokens << format_signed(local)
            validate_dimensions(nx, ny, "negative pattern dimensions")
            spec = Numbers::CellSpec.from_local(@state, local,
                                                @element_offset)
            read_cell_rows(nx, ny, spec)
          end

          def format_raw_primitive
            case @id
            when 2 then format_point_list_parameter
            when 8 then format_raw_polygon_set
            when 9 then format_raw_cell_array
            when 10 then format_raw_gdp
            else format_raw_primitive_tail
            end
          end

          def format_raw_primitive_tail
            case @id
            when 13 then format_raw_arc3pt(false)
            when 14 then format_raw_arc3pt(true)
            when 15 then format_raw_arc_ctr(false)
            when 16 then format_raw_arc_ctr(true)
            else format_raw_primitive_tail_more
            end
          end

          def format_raw_primitive_tail_more
            case @id
            when 18 then format_raw_ellipse_arc(false)
            when 19 then format_raw_ellipse_arc(true)
            else format_raw_fallback
            end
          end

          def format_raw_polygon_set
            until @cursor.empty?
              @tokens << format_point
              flag = @cursor.read_signed(@state.integer_bits, "edge flag")
              @tokens << token_or_signed(Names.edge_flag_name(flag), flag)
            end
          end

          def format_raw_cell_array
            3.times { @tokens << format_point }
            nx = @cursor.read_signed(@state.integer_bits, "nx")
            ny = @cursor.read_signed(@state.integer_bits, "ny")
            local = @cursor.read_signed(@state.integer_bits,
                                        "local colour precision")
            mode = @cursor.read_signed(@state.integer_bits,
                                       "cell representation mode")
            validate_dimensions(nx, ny, "negative cell array dimensions")
            validate_cell_mode(mode)
            @tokens << format_signed(nx)
            @tokens << format_signed(ny)
            @tokens << format_signed(local)
            spec = Numbers::CellSpec.from_local(@state, local,
                                                @element_offset)
            read_cell_rows(nx, ny, spec)
          end

          def validate_dimensions(columns, rows, detail)
            return if columns >= 0 && rows >= 0

            raise ClearTextError.build(
              :malformed_binary_parameters, @element_offset, detail: detail
            )
          end

          def validate_cell_mode(mode)
            return if mode == 1

            raise ClearTextError.build(
              :malformed_binary_parameters, @element_offset,
              detail: "cell representation mode #{mode} cannot be rendered"
            )
          end

          def read_cell_rows(columns, rows, spec)
            reader = Numbers::BitReader.new(@cursor.remaining_bytes)
            rows.times do
              reader.align16
              columns.times { format_colour_cell(reader, spec) }
            end
            @cursor.consume_rest
          end

          def format_raw_gdp
            gdp_id = @cursor.read_signed(@state.integer_bits, "GDP identifier")
            @tokens << format_signed(gdp_id)
            @tokens << format_point until @cursor.empty?
          end

          def format_raw_arc3pt(close)
            3.times { @tokens << format_point }
            append_close_type if close
          end

          def format_raw_arc_ctr(close)
            3.times { @tokens << format_point }
            @tokens << format_vdc
            append_close_type if close
          end

          def format_raw_ellipse_arc(close)
            5.times { @tokens << format_point }
            append_close_type if close
          end

          def append_close_type
            close = @cursor.read_signed(@state.integer_bits, "close type")
            @tokens << token_or_signed(Names.close_type_name(close), close)
          end

          def format_raw_attribute
            case @id
            when 16 then format_raw_orientation
            when 18 then format_raw_text_alignment
            else format_raw_fallback
            end
          end

          def format_raw_orientation
            @tokens << format_point
            @tokens << format_point
          end

          def format_raw_text_alignment
            h = @cursor.read_signed(@state.integer_bits,
                                    "horizontal alignment")
            v = @cursor.read_signed(@state.integer_bits, "vertical alignment")
            ch = @cursor.read_real(@state.real_precision,
                                   "continuous horizontal alignment")
            cv = @cursor.read_real(@state.real_precision,
                                   "continuous vertical alignment")
            @tokens << token_or_signed(Names.horizontal_alignment_name(h), h)
            @tokens << token_or_signed(Names.vertical_alignment_name(v), v)
            @tokens << format_real(ch)
            @tokens << format_real(cv)
          end

          def format_raw_fallback
            data = @cursor.remaining_bytes
            @tokens << format_string(data) unless data.empty?
            @cursor.consume_rest
          end
        end
      end
    end
  end
end
