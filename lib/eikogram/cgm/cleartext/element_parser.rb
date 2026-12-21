# frozen_string_literal: true

module Eikogram
  module Cgm
    module ClearText
      # Decodes the parameter tokens of one clear-text element into the
      # canonical binary parameter octets of that element, carrying out the
      # precision switches of ISO/IEC 8632-1 as the parser walks the stream.
      # The decoding mirrors the binary parameter types of the standard, and
      # returns the state transition that the element carries out after its
      # parameters decode.
      # rubocop:disable-next Metrics/ClassLength
      class ElementParser
        def initialize(raw, spec, cursor, state)
          @raw = raw
          @spec = spec
          @cursor = cursor
          @state = state
          @out = +"".b
        end

        def parse
          effect = parse_parameters
          effect = [:reset_picture] if begin_picture?
          [@out, effect]
        end

        private

        def begin_picture?
          @raw.element_class.zero? && @raw.identifier == 3
        end

        # The dispatch over the parameter layouts that the inventory defines.
        # rubocop:disable-next Metrics/MethodLength, Metrics/CyclomaticComplexity
        def parse_parameters
          case @spec.kind
          when :empty then nil
          when :string then parse_string_parameter
          when :version then parse_version_parameter
          when :precision then parse_precision_parameter
          when :real_precision then parse_real_precision_parameter
          when :vdc_type then parse_vdc_type_parameter
          when :enum then parse_enum_parameter
          when :coding_announcer then parse_coding_announcer_parameter
          when :scaling_mode then parse_scaling_mode_parameter
          when :colour then parse_colour_parameter
          when :colour_index then parse_colour_index_parameter
          when :index then parse_index_parameter
          when :real then parse_real_parameter
          when :vdc then parse_vdc_parameter
          when :line_size, :edge_size, :marker_size
            parse_size_parameter
          when :point_list then parse_point_list_parameter
          when :extent then parse_extent_parameter
          when :circle then parse_circle_parameter
          when :ellipse then parse_ellipse_parameter
          when :text then parse_text_parameter
          when :restricted_text then parse_restricted_text_parameter
          when :font_list then parse_font_list_parameter
          when :raw then parse_raw_parameter
          end
        end

        # -- simple parameter layouts ----------------------------------------

        def parse_string_parameter
          bytes, = @cursor.string("string")
          Numbers.push_string(@out, bytes)
          nil
        end

        def parse_version_parameter
          value, offset = @cursor.int("version")
          Numbers.push_signed(@out, value, @state.integer_bits, offset,
                              "version")
          nil
        end

        def parse_precision_parameter
          value, offset = @cursor.int("precision")
          bits = Numbers.precision_bits(value)
          if bits.nil?
            raise ClearTextError.build(:unsupported_precision, offset,
                                       value: value)
          end
          Numbers.push_signed(@out, value, @state.integer_bits, offset,
                              "precision")
          precision_effect(bits, offset)
        end

        def precision_effect(bits, offset)
          key = [@raw.element_class, @raw.identifier]
          effects = {
            [1, 4] => :integer_precision,
            [1, 6] => :index_precision,
            [1, 7] => :colour_precision,
            [1, 13] => :name_precision,
            [3, 1] => :vdc_integer_precision,
          }
          kind = effects[key]
          @cursor.wrong(offset, "unknown precision element") if kind.nil?
          [kind, bits]
        end

        def parse_real_precision_parameter
          form = parse_real_form_token
          first, first_offset = @cursor.int("real precision width")
          second, = @cursor.int("real precision width")
          precision = real_precision(form, first, second, first_offset)
          push_real_precision(precision, first_offset)
          real_precision_effect(precision)
        end

        def parse_real_form_token
          token = @cursor.next_token("real precision form")
          case token.kind
          when :word then real_form_word(token)
          when :number then real_form_number(token)
          else @cursor.wrong(token.offset, "expected FIXED or FLOATING")
          end
        end

        def real_form_word(token)
          case token.value
          when "FIXED" then 0
          when "FLOATING" then 1
          else
            raise ClearTextError.build(
              :unknown_enum_value, token.offset,
              vocabulary: "real precision form", value: token.value
            )
          end
        end

        def real_form_number(token)
          value = Numbers.parse_integer_literal(token.value)
          return value if [0, 1].include?(value)

          raise ClearTextError.build(
            :value_out_of_range, token.offset,
            detail: "real precision form must be 0 or 1"
          )
        end

        def real_precision(form, first, second, offset)
          precision = Numbers.real_form_from_parts(form, first, second)
          return precision if precision

          raise ClearTextError.build(
            :value_out_of_range, offset,
            detail: "invalid real precision form"
          )
        end

        def push_real_precision(precision, offset)
          form, first, second = Numbers.real_form_parts(precision)
          Numbers.push_signed(@out, form, @state.integer_bits, offset, "form")
          Numbers.push_signed(@out, first, @state.integer_bits, offset, "width")
          Numbers.push_signed(@out, second, @state.integer_bits, offset,
                              "width")
        end

        def real_precision_effect(precision)
          if [@raw.element_class, @raw.identifier] == [1, 5]
            [:real_precision, precision]
          else
            [:vdc_real_precision, precision]
          end
        end

        def parse_vdc_type_parameter
          value, offset = @cursor.enum_value(:vdc_types, "VDC type")
          Numbers.push_signed(@out, value, @state.integer_bits, offset,
                              "VDC type")
          [:vdc_type, value]
        end

        def parse_enum_parameter
          value, offset = @cursor.enum_value(@spec.vocabulary,
                                             "enumerated value")
          Numbers.push_signed(@out, value, @state.integer_bits, offset,
                              "enumerated value")
          enum_effect(value)
        end

        def enum_effect(value)
          key = [@raw.element_class, @raw.identifier]
          effects = {
            [2, 2] => :colour_selection_mode,
            [2, 3] => :line_width_spec_mode,
            [2, 4] => :marker_size_spec_mode,
            [2, 5] => :edge_width_spec_mode,
          }
          kind = effects[key]
          kind && [kind, value]
        end

        def parse_coding_announcer_parameter
          value, offset = @cursor.enum_value(:coding_announcers,
                                             "coding announcer")
          Numbers.push_signed(@out, value, @state.integer_bits, offset,
                              "coding announcer")
          nil
        end

        def parse_scaling_mode_parameter
          mode, offset = @cursor.enum_value(:scaling_modes, "scaling mode")
          Numbers.push_signed(@out, mode, @state.integer_bits, offset, "mode")
          factor, factor_offset = @cursor.real("scale factor")
          Numbers.push_real(@out, factor, @state.real_precision,
                            factor_offset, "scale factor")
          nil
        end

        def parse_colour_parameter
          parse_colour
          nil
        end

        def parse_colour_index_parameter
          value, offset = parse_uint(@state.colour_index_bits, "colour index")
          Numbers.push_unsigned(@out, value, @state.colour_index_bits, offset,
                                "colour index")
          nil
        end

        def parse_index_parameter
          value, offset = @cursor.int("index")
          Numbers.push_signed(@out, value, @state.index_bits, offset, "index")
          nil
        end

        def parse_real_parameter
          value, offset = @cursor.real("real")
          Numbers.push_real(@out, value, @state.real_precision, offset,
                            "real")
          nil
        end

        def parse_vdc_parameter
          value, offset = parse_vdc_scalar("VDC value")
          push_vdc(value, offset)
          nil
        end

        def parse_size_parameter
          if size_mode == :absolute
            value, offset = parse_vdc_scalar("size")
            push_vdc(value, offset)
          else
            value, offset = @cursor.real("size")
            Numbers.push_real(@out, value, @state.real_precision, offset,
                              "size")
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

        def parse_extent_parameter
          2.times do
            point, offset = parse_point("extent corner")
            push_point(point, offset)
          end
          nil
        end

        def parse_circle_parameter
          centre, offset = parse_point("centre")
          push_point(centre, offset)
          radius, radius_offset = parse_vdc_scalar("radius")
          push_vdc(radius, radius_offset)
          nil
        end

        def parse_ellipse_parameter
          3.times do
            point, offset = parse_point("ellipse point")
            push_point(point, offset)
          end
          nil
        end

        def parse_text_parameter
          position, offset = parse_point("text position")
          push_point(position, offset)
          push_final_flag
          bytes, = @cursor.string("text string")
          Numbers.push_string(@out, bytes)
          nil
        end

        def parse_restricted_text_parameter
          width, width_offset = parse_vdc_scalar("delta width")
          push_vdc(width, width_offset)
          height, height_offset = parse_vdc_scalar("delta height")
          push_vdc(height, height_offset)
          position, offset = parse_point("text position")
          push_point(position, offset)
          push_final_flag
          bytes, = @cursor.string("text string")
          Numbers.push_string(@out, bytes)
          nil
        end

        def push_final_flag
          flag, offset = parse_flag_word("final flag", "NOTFINAL", "FINAL")
          Numbers.push_signed(@out, flag, @state.integer_bits, offset,
                              "final flag")
        end

        def parse_font_list_parameter
          until @cursor.empty?
            bytes, = @cursor.string("font name")
            Numbers.push_string(@out, bytes)
          end
          nil
        end

        # -- coordinates and colours -----------------------------------------

        def parse_vdc_scalar(what)
          return @cursor.real(what) if @state.vdc_type == :real

          value, offset = @cursor.int(what)
          parse_signed_bits(value, @state.vdc_integer_bits, offset, "VDC")
          [value.to_f, offset]
        end

        def parse_point(what)
          start = @cursor.offset
          return parenthesized_point(what, start) if parenthesized?

          x, = parse_vdc_scalar(what)
          y, = parse_vdc_scalar(what)
          [[x, y], start]
        end

        def parenthesized?
          @cursor.peek&.kind == :lparen
        end

        def parenthesized_point(what, start)
          @cursor.next_token("point")
          x, x_offset = parse_vdc_scalar(what)
          if @cursor.peek&.kind == :rparen
            @cursor.wrong(@cursor.offset,
                          "parenthesized point must hold two VDC numbers")
          end
          y, = parse_vdc_scalar(what)
          close_point(x_offset)
          [[x, y], start]
        end

        def close_point(x_offset)
          token = @cursor.peek
          if token.nil?
            @cursor.wrong(x_offset,
                          "parenthesized point is not closed")
          end
          unless token.kind == :rparen
            @cursor.wrong(
              token.offset,
              "parenthesized point must hold exactly two VDC numbers",
            )
          end
          @cursor.next_token("point")
        end

        def push_vdc(value, offset)
          if @state.vdc_type == :real
            Numbers.push_real(@out, value, @state.vdc_real_precision, offset,
                              "VDC")
          else
            push_integer_vdc(value, offset)
          end
        end

        def push_integer_vdc(value, offset)
          unless value == value.to_i
            raise ClearTextError.build(
              :value_out_of_range, offset,
              detail: "VDC value #{value} is not an integer"
            )
          end
          Numbers.push_signed(@out, value.to_i, @state.vdc_integer_bits,
                              offset, "VDC")
        end

        def push_point(point, offset)
          push_vdc(point[0], offset)
          push_vdc(point[1], offset)
        end

        def parse_uint(bits, what)
          value, offset = @cursor.int(what)
          parse_unsigned_bits(value, bits, offset, what)
          [value, offset]
        end

        def parse_signed_bits(value, bits, offset, what)
          min = -(1 << (bits - 1))
          max = (1 << (bits - 1)) - 1
          return if value.between?(min, max)

          raise ClearTextError.build(
            :value_out_of_range, offset,
            detail: "#{what} value #{value} does not fit in a signed " \
                    "#{bits}-bit field"
          )
        end

        def parse_unsigned_bits(value, bits, offset, what)
          if value.negative?
            raise ClearTextError.build(
              :value_out_of_range, offset,
              detail: "#{what} value #{value} is negative"
            )
          end
          return if value <= (1 << bits) - 1

          raise ClearTextError.build(
            :value_out_of_range, offset,
            detail: "#{what} value #{value} does not fit in an unsigned " \
                    "#{bits}-bit field"
          )
        end

        def parse_colour
          if @state.colour_selection_mode == :direct
            parse_direct_colour
          else
            parse_colour_index
          end
        end

        def parse_colour_index
          value, offset = parse_uint(@state.colour_index_bits, "colour index")
          Numbers.push_unsigned(@out, value, @state.colour_index_bits, offset,
                                "colour index")
        end

        def parse_direct_colour
          parenthesized = parenthesized?
          @cursor.next_token("colour") if parenthesized
          3.times { parse_colour_component(@state.colour_bits) }
          close_colour(parenthesized,
                       "a parenthesized colour must hold three components")
        end

        def parse_colour_component(bits)
          value, offset = parse_uint(bits, "colour component")
          Numbers.push_unsigned(@out, value, bits, offset, "colour component")
        end

        def close_colour(parenthesized, detail)
          return unless parenthesized

          token = @cursor.next_token("colour")
          @cursor.wrong(token.offset, detail) unless token.kind == :rparen
        end

        def parse_colour_cell(spec, writer)
          if spec.mode == :direct
            parse_direct_colour_cell(spec.bits, writer)
          else
            value, = parse_uint(spec.bits, "colour cell")
            writer.push(value, spec.bits)
          end
        end

        def parse_direct_colour_cell(bits, writer)
          parenthesized = parenthesized?
          @cursor.next_token("colour cell") if parenthesized
          3.times do
            value, = parse_uint(bits, "colour component")
            writer.push(value, bits)
          end
          return unless parenthesized

          token = @cursor.next_token("colour cell")
          unless token.kind == :rparen
            @cursor.wrong(token.offset,
                          "a parenthesized cell holds exactly three components")
          end
        end

        # -- point lists and cell arrays -------------------------------------

        def parse_point_list_parameter
          parse_point_list(@raw.incremental)
          nil
        end

        def parse_point_list(incremental)
          if incremental
            parse_incremental_point_list
          else
            parse_absolute_point_list
          end
        end

        def parse_incremental_point_list
          current, offset = parse_point("point")
          push_point(current, offset)
          until @cursor.empty?
            delta, delta_offset = parse_point("delta")
            current = [current[0] + delta[0], current[1] + delta[1]]
            push_point(current, delta_offset)
          end
        end

        def parse_absolute_point_list
          until @cursor.empty?
            point, offset = parse_point("point")
            push_point(point, offset)
          end
        end

        def parse_polygon_set(incremental)
          current = [0.0, 0.0]
          first = true
          until @cursor.empty?
            point, offset = polygon_vertex(incremental, current, first)
            current = point
            first = false
            push_point(point, offset)
            flag, flag_offset = parse_edge_flag
            Numbers.push_signed(@out, flag, @state.integer_bits, flag_offset,
                                "edge flag")
          end
        end

        def polygon_vertex(incremental, current, first)
          return parse_point("polygon vertex") unless incremental

          delta, offset = parse_point("polygon vertex")
          point = if first
                    delta
                  else
                    [current[0] + delta[0],
                     current[1] + delta[1]]
                  end
          [point, offset]
        end

        def parse_cell_array
          3.times do
            point, offset = parse_point("cell array corner")
            push_point(point, offset)
          end
          nx, nx_offset = @cursor.int("nx")
          ny, ny_offset = @cursor.int("ny")
          validate_dimensions(nx, ny, nx_offset,
                              "cell array dimensions must be non-negative")
          local, local_offset = @cursor.int("local colour precision")
          spec = Numbers::CellSpec.from_local(@state, local, local_offset)
          push_cell_header(nx, ny, local, [nx_offset, ny_offset, local_offset])
          Numbers.push_signed(@out, 1, @state.integer_bits, local_offset,
                              "cell representation mode")
          write_cell_data(nx, ny, spec)
        end

        def parse_pattern_table
          index, index_offset = @cursor.int("pattern index")
          Numbers.push_signed(@out, index, @state.index_bits, index_offset,
                              "pattern index")
          nx, nx_offset = @cursor.int("nx")
          ny, ny_offset = @cursor.int("ny")
          validate_dimensions(nx, ny, nx_offset,
                              "pattern dimensions must be non-negative")
          local, local_offset = @cursor.int("local colour precision")
          spec = Numbers::CellSpec.from_local(@state, local, local_offset)
          push_cell_header(nx, ny, local, [nx_offset, ny_offset, local_offset])
          write_cell_data(nx, ny, spec)
        end

        def push_cell_header(columns, rows, local, offsets)
          columns_offset, rows_offset, local_offset = offsets
          Numbers.push_signed(@out, columns, @state.integer_bits,
                              columns_offset, "nx")
          Numbers.push_signed(@out, rows, @state.integer_bits, rows_offset,
                              "ny")
          Numbers.push_signed(@out, local, @state.integer_bits, local_offset,
                              "local colour precision")
        end

        def validate_dimensions(columns, rows, offset, detail)
          limit = 0xFFFFFFFF
          return if columns >= 0 && rows >= 0 &&
            columns <= limit && rows <= limit

          raise ClearTextError.build(:value_out_of_range, offset,
                                     detail: detail)
        end

        def write_cell_data(columns, rows, spec)
          writer = Numbers::BitWriter.new
          rows.times do
            writer.align16
            columns.times { parse_colour_cell(spec, writer) }
          end
          @out << writer.finish
        end

        # -- flag words ------------------------------------------------------

        def parse_flag_word(what, zero, one)
          token = @cursor.next_token(what)
          case token.kind
          when :word then flag_word(token, what, zero, one)
          when :number then flag_number(token, what)
          else @cursor.wrong(token.offset, "expected #{what}")
          end
        end

        def flag_word(token, what, zero, one)
          return [0, token.offset] if token.value == zero
          return [1, token.offset] if token.value == one

          raise ClearTextError.build(:unknown_enum_value, token.offset,
                                     vocabulary: what, value: token.value)
        end

        def flag_number(token, what)
          value = Numbers.parse_integer_literal(token.value)
          return [value, token.offset] if [0, 1].include?(value)

          raise ClearTextError.build(
            :value_out_of_range, token.offset,
            detail: "#{what} must be 0 or 1"
          )
        end

        def parse_close_type
          token = @cursor.next_token("close type")
          case token.kind
          when :word then close_type_word(token)
          when :number then close_type_number(token)
          else @cursor.wrong(token.offset, "expected a close type")
          end
        end

        def close_type_word(token)
          value = Names.close_type(token.value)
          if value.nil?
            raise ClearTextError.build(:unknown_enum_value, token.offset,
                                       vocabulary: "close type",
                                       value: token.value)
          end
          [value, token.offset]
        end

        def close_type_number(token)
          value = Numbers.parse_integer_literal(token.value)
          return [value, token.offset] if [0, 1].include?(value)

          raise ClearTextError.build(
            :value_out_of_range, token.offset,
            detail: "close type must be 0 or 1"
          )
        end

        def parse_edge_flag
          token = @cursor.next_token("edge flag")
          case token.kind
          when :word then edge_flag_word(token)
          when :number then edge_flag_number(token)
          else @cursor.wrong(token.offset, "expected an edge flag")
          end
        end

        def edge_flag_word(token)
          value = Names.edge_flag(token.value)
          if value.nil?
            raise ClearTextError.build(:unknown_enum_value, token.offset,
                                       vocabulary: "edge flag",
                                       value: token.value)
          end
          [value, token.offset]
        end

        def edge_flag_number(token)
          value = Numbers.parse_integer_literal(token.value)
          return [value, token.offset] if (0..3).cover?(value)

          raise ClearTextError.build(
            :value_out_of_range, token.offset,
            detail: "edge flag must be between 0 and 3"
          )
        end

        # -- raw element layouts ---------------------------------------------

        def parse_raw_parameter
          case @raw.element_class
          when 0 then parse_raw_delimiter
          when 1 then parse_raw_metafile_descriptor
          when 2 then parse_raw_picture_descriptor
          when 4 then parse_raw_primitive
          when 5 then parse_raw_attribute
          else parse_raw_fallback
          end
          nil
        end

        def parse_raw_delimiter
          case @raw.identifier
          when 0, 8 then nil
          when 6, 16 then parse_raw_identifier
          else parse_raw_fallback
          end
        end

        def parse_raw_identifier
          return if @cursor.empty?

          value, offset = @cursor.int("segment/symbol identifier")
          Numbers.push_signed(@out, value, @state.integer_bits, offset,
                              "segment/symbol identifier")
        end

        def parse_raw_metafile_descriptor
          case @raw.identifier
          when 9 then parse_raw_colour_value_extent
          when 11 then parse_raw_charset_list
          else parse_raw_fallback
          end
        end

        def parse_raw_colour_value_extent
          6.times do
            value, offset = @cursor.int("colour value extent")
            Numbers.push_signed(@out, value, @state.integer_bits, offset,
                                "colour value extent")
          end
        end

        def parse_raw_charset_list
          until @cursor.empty?
            token = @cursor.next_token("character set designator")
            designator = parse_charset_designator(token)
            Numbers.push_signed(@out, designator, @state.integer_bits,
                                token.offset, "character set designator")
            tail, = @cursor.string("character set tail")
            Numbers.push_string(@out, tail)
          end
        end

        def parse_charset_designator(token)
          case token.kind
          when :word then charset_designator_word(token)
          when :number then number_token(token)
          else
            @cursor.wrong(token.offset, "expected a character set designator")
          end
        end

        def charset_designator_word(token)
          value = Names.charset_designator(token.value)
          return value unless value.nil?

          raise ClearTextError.build(
            :unknown_enum_value, token.offset,
            vocabulary: "character set designator", value: token.value
          )
        end

        def parse_raw_picture_descriptor
          case @raw.identifier
          when 8 then parse_raw_device_viewport
          when 10 then parse_raw_viewport_mapping
          when 11 then parse_raw_line_representation
          when 12 then parse_raw_marker_representation
          else parse_raw_picture_descriptor_tail
          end
        end

        def parse_raw_picture_descriptor_tail
          case @raw.identifier
          when 13 then parse_raw_text_representation
          when 14 then parse_raw_fill_representation
          when 15 then parse_raw_edge_representation
          when 18 then parse_pattern_table
          else parse_raw_fallback
          end
        end

        def parse_raw_device_viewport
          2.times do
            point, offset = parse_point("device viewport corner")
            push_point(point, offset)
          end
        end

        def parse_raw_viewport_mapping
          first_token = @cursor.next_token("viewport mapping type")
          first = parse_viewport_mapping(first_token)
          second_token = @cursor.next_token("viewport horizontal mapping")
          second = parse_viewport_alignment(second_token)
          third_token = @cursor.next_token("viewport vertical mapping")
          third = parse_viewport_alignment(third_token)
          push_viewport_mapping_values(
            [[first, first_token.offset], [second, second_token.offset],
             [third, third_token.offset]],
          )
        end

        def push_viewport_mapping_values(entries)
          entries.each do |value, offset|
            Numbers.push_signed(@out, value, @state.integer_bits, offset,
                                "viewport mapping")
          end
        end

        def parse_viewport_mapping(token)
          case token.kind
          when :word then viewport_mapping_word(token)
          when :number then number_token(token)
          else
            @cursor.wrong(token.offset, "expected a viewport mapping value")
          end
        end

        def viewport_mapping_word(token)
          value = Names.viewport_mapping(token.value)
          return value unless value.nil?

          raise ClearTextError.build(
            :unknown_enum_value, token.offset,
            vocabulary: "viewport mapping", value: token.value
          )
        end

        def parse_viewport_alignment(token)
          case token.kind
          when :word then viewport_alignment_word(token)
          when :number then number_token(token)
          else
            @cursor.wrong(token.offset, "expected a viewport alignment value")
          end
        end

        def viewport_alignment_word(token)
          value = Names.viewport_alignment(token.value)
          return value unless value.nil?

          raise ClearTextError.build(
            :unknown_enum_value, token.offset,
            vocabulary: "viewport alignment", value: token.value
          )
        end

        def parse_raw_line_representation
          push_index_parameter("bundle index")
          push_index_parameter("line type")
          push_real_parameter("line width")
          parse_colour
        end

        def parse_raw_marker_representation
          push_index_parameter("bundle index")
          push_index_parameter("marker type")
          push_real_parameter("marker size")
          parse_colour
        end

        def parse_raw_text_representation
          push_index_parameter("bundle index")
          push_index_parameter("font index")
          precision, offset = @cursor.enum_value(:text_precisions,
                                                 "text precision")
          Numbers.push_signed(@out, precision, @state.index_bits, offset,
                              "text precision")
          push_real_parameter("character spacing")
          push_real_parameter("character expansion")
          parse_colour
        end

        def parse_raw_fill_representation
          push_index_parameter("bundle index")
          style, offset = @cursor.enum_value(:interior_styles,
                                             "interior style")
          Numbers.push_signed(@out, style, @state.index_bits, offset,
                              "interior style")
          parse_colour
          push_index_parameter("pattern index")
          push_index_parameter("hatch index")
        end

        def parse_raw_edge_representation
          push_index_parameter("bundle index")
          push_index_parameter("edge type")
          push_real_parameter("edge width")
          parse_colour
        end

        def push_index_parameter(what)
          value, offset = @cursor.int(what)
          Numbers.push_signed(@out, value, @state.index_bits, offset, what)
        end

        def push_real_parameter(what)
          value, offset = @cursor.real(what)
          Numbers.push_real(@out, value, @state.real_precision, offset, what)
        end

        def parse_raw_primitive
          case @raw.identifier
          when 2 then parse_point_list(@raw.incremental)
          when 8 then parse_polygon_set(@raw.incremental)
          when 9 then parse_cell_array
          when 10 then parse_raw_gdp
          else parse_raw_primitive_tail
          end
        end

        def parse_raw_primitive_tail
          case @raw.identifier
          when 13 then parse_raw_arc3pt(false)
          when 14 then parse_raw_arc3pt(true)
          when 15 then parse_raw_arc_ctr(false)
          when 16 then parse_raw_arc_ctr(true)
          else parse_raw_primitive_tail_more
          end
        end

        def parse_raw_primitive_tail_more
          case @raw.identifier
          when 18 then parse_raw_ellipse_arc(false)
          when 19 then parse_raw_ellipse_arc(true)
          else parse_raw_fallback
          end
        end

        def parse_raw_gdp
          id, offset = @cursor.int("GDP identifier")
          Numbers.push_signed(@out, id, @state.integer_bits, offset,
                              "GDP identifier")
          until @cursor.empty?
            point, point_offset = parse_point("GDP point")
            push_point(point, point_offset)
          end
        end

        def parse_raw_arc3pt(close)
          3.times do
            point, offset = parse_point("arc point")
            push_point(point, offset)
          end
          push_close_type if close
        end

        def parse_raw_arc_ctr(close)
          centre, offset = parse_point("centre")
          push_point(centre, offset)
          2.times do
            vector, vector_offset = parse_point("arc vector")
            push_point(vector, vector_offset)
          end
          radius, radius_offset = parse_vdc_scalar("radius")
          push_vdc(radius, radius_offset)
          push_close_type if close
        end

        def parse_raw_ellipse_arc(close)
          3.times do
            point, offset = parse_point("ellipse point")
            push_point(point, offset)
          end
          2.times do
            vector, vector_offset = parse_point("arc vector")
            push_point(vector, vector_offset)
          end
          push_close_type if close
        end

        def push_close_type
          close, offset = parse_close_type
          Numbers.push_signed(@out, close, @state.integer_bits, offset,
                              "close type")
        end

        def parse_raw_attribute
          case @raw.identifier
          when 16 then parse_raw_orientation
          when 18 then parse_raw_text_alignment
          else parse_raw_fallback
          end
        end

        def parse_raw_orientation
          2.times do
            vector, offset = parse_point("orientation vector")
            push_point(vector, offset)
          end
        end

        def parse_raw_text_alignment
          h_token = @cursor.next_token("horizontal alignment")
          h = parse_alignment(h_token, true)
          v_token = @cursor.next_token("vertical alignment")
          v = parse_alignment(v_token, false)
          Numbers.push_signed(@out, h, @state.integer_bits, h_token.offset,
                              "horizontal alignment")
          Numbers.push_signed(@out, v, @state.integer_bits, v_token.offset,
                              "vertical alignment")
          push_real_parameter("continuous horizontal alignment")
          push_real_parameter("continuous vertical alignment")
        end

        def parse_alignment(token, horizontal)
          case token.kind
          when :word then alignment_word(token, horizontal)
          when :number then number_token(token)
          else @cursor.wrong(token.offset, "expected an alignment value")
          end
        end

        def alignment_word(token, horizontal)
          value = alignment_value(token.value, horizontal)
          return value unless value.nil?

          axis = horizontal ? "horizontal" : "vertical"
          vocabulary = "#{axis} alignment"
          raise ClearTextError.build(:unknown_enum_value, token.offset,
                                     vocabulary: vocabulary, value: token.value)
        end

        def alignment_value(text, horizontal)
          if horizontal
            Names.horizontal_alignment(text)
          else
            Names.vertical_alignment(text)
          end
        end

        def number_token(token)
          value = Numbers.parse_integer_literal(token.value)
          return value unless value.nil?

          raise ClearTextError.build(:invalid_number, token.offset,
                                     text: token.value)
        end

        def parse_raw_fallback
          return if @cursor.empty?
          return parse_raw_string if @cursor.remaining == 1 &&
            @cursor.peek.kind == :string

          first = true
          until @cursor.empty?
            token = @cursor.next_token("raw parameter")
            @out << " " unless first
            first = false
            append_raw_token(token)
          end
        end

        def parse_raw_string
          bytes = @cursor.peek.value
          @cursor.next_token("raw string")
          @out << bytes
        end

        def append_raw_token(token)
          case token.kind
          when :word, :number then @out << token.value
          when :string then append_escaped_raw_string(token.value)
          when :lparen then @out << "("
          when :rparen then @out << ")"
          end
        end

        def append_escaped_raw_string(bytes)
          @out << "'"
          bytes.each_byte do |byte|
            @out << "'" if byte == 0x27
            @out << byte
          end
          @out << "'"
        end
      end
    end
  end
end
