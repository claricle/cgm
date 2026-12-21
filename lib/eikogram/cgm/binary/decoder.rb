# frozen_string_literal: true

module Eikogram
  module Cgm
    module Binary
      # Decodes the parameter list of one element into typed parameters, with
      # the widths that the parser state declares at the position of the
      # element. Decoding returns nil when the octets do not match the data
      # types of the element, which the parser reports as Eikogram::Cgm::BadLength.
      module Decoder
        # The default colour model of the standard is RGB, so a direct colour
        # value carries three components. The COLOUR MODEL element is not part
        # of this slice, and no decoded element changes the component count.
        DIRECT_COLOUR_COMPONENTS = 3

        # The constructors of the two real forms, keyed by the form that the
        # REAL PRECISION and VDC REAL PRECISION elements declare.
        REAL_FORMS = {
          fixed: ->(first, second) { Precision::Real.fixed(first, second) },
          floating: ->(first, second) {
            Precision::Real.floating(first, second)
          },
        }.freeze

        DECODERS = {
          empty: ->(_cursor, _state, _vocabulary) { Parameters::Empty.new },
          raw: ->(cursor, _state, _vocabulary) {
            Parameters::Raw.new(octets: cursor.read_rest)
          },
          integer: ->(cursor, state, _vocabulary) {
            integer_value(cursor, state)
          },
          version: lambda do |cursor, state, _vocabulary|
            value = integer_value(cursor, state)
            value && Parameters::Version.new(version: value.value)
          end,
          precision: ->(cursor, state, _vocabulary) {
            precision_value(cursor, state)
          },
          real_precision: ->(cursor, state, _vocabulary) {
            real_precision_value(cursor, state)
          },
          vdc_type: lambda do |cursor, state, vocabulary|
            enumerated = enumerated_value(cursor, state, vocabulary)
            enumerated && Parameters::VdcType.new(vdc_type: enumerated.meaning)
          end,
          coding_announcer: lambda do |cursor, state, vocabulary|
            enumerated = enumerated_value(cursor, state, vocabulary)
            next unless enumerated

            Parameters::CodingAnnouncer.new(announcer: enumerated.meaning)
          end,
          enum: ->(cursor, state, vocabulary) {
            enumerated_value(cursor, state, vocabulary)
          },
          scaling_mode: ->(cursor, state, _vocabulary) {
            scaling_mode_value(cursor, state)
          },
          string: ->(cursor, _state, _vocabulary) { string_value(cursor) },
          font_list: ->(cursor, _state, _vocabulary) {
            font_list_value(cursor)
          },
          point_list: ->(cursor, state, _vocabulary) {
            point_list_value(cursor, state)
          },
          extent: ->(cursor, state, _vocabulary) {
            extent_value(cursor, state)
          },
          circle: ->(cursor, state, _vocabulary) {
            circle_value(cursor, state)
          },
          ellipse: ->(cursor, state, _vocabulary) {
            ellipse_value(cursor, state)
          },
          text: ->(cursor, state, _vocabulary) { text_value(cursor, state) },
          restricted_text: ->(cursor, state, _vocabulary) {
            restricted_text_value(cursor, state)
          },
          colour: ->(cursor, state, _vocabulary) {
            colour_value(cursor, state)
          },
          index: ->(cursor, state, _vocabulary) { index_value(cursor, state) },
          colour_index: ->(cursor, state, _vocabulary) {
            colour_index_value(cursor, state)
          },
          real: ->(cursor, state, _vocabulary) { real_value(cursor, state) },
          vdc: ->(cursor, state, _vocabulary) { vdc_value_of(cursor, state) },
          line_size: lambda do |cursor, state, _vocabulary|
            size_value(cursor, state, state.line_width_spec_mode)
          end,
          marker_size: lambda do |cursor, state, _vocabulary|
            size_value(cursor, state, state.marker_size_spec_mode)
          end,
          edge_size: lambda do |cursor, state, _vocabulary|
            size_value(cursor, state, state.edge_width_spec_mode)
          end,
        }.freeze

        module_function

        def decode(spec, octets, state)
          cursor = Cursor.new(octets)
          parameters = DECODERS.fetch(spec.kind).call(cursor, state,
                                                      spec.vocabulary_table)
          return nil unless parameters
          return nil unless cursor.empty?

          parameters
        end

        def integer_value(cursor, state)
          value = cursor.read_signed(state.integer_bits)
          value && Parameters::IntegerValue.new(value:)
        end

        def precision_value(cursor, state)
          value = cursor.read_signed(state.integer_bits)
          return nil unless value && Precision.integer?(value)

          Parameters::Precision.new(bits: value)
        end

        def real_precision_value(cursor, state)
          form = cursor.read_signed(state.integer_bits)
          first = form && cursor.read_signed(state.integer_bits)
          second = first && cursor.read_signed(state.integer_bits)
          precision = second && real_precision_of(form, first, second)
          return nil unless precision&.valid?

          Parameters::RealPrecision.new(precision:)
        end

        def enumerated_value(cursor, state, vocabulary)
          value = cursor.read_signed(state.integer_bits)
          meaning = value && vocabulary && vocabulary[value]
          return nil unless meaning

          Parameters::Enumerated.new(value:, meaning:)
        end

        def scaling_mode_value(cursor, state)
          value = cursor.read_signed(state.integer_bits)
          mode = value && Catalogue::VOCABULARIES[:scaling_modes][value]
          factor = mode && cursor.read_real(state.real_precision)
          return nil unless factor

          Parameters::ScalingMode.new(mode:, scale_factor: factor)
        end

        def string_value(cursor)
          value = cursor.read_string
          value && Parameters::CharacterString.new(value:)
        end

        def font_list_value(cursor)
          fonts = []
          until cursor.empty?
            font = cursor.read_string
            return nil unless font

            fonts << font
          end
          Parameters::FontList.new(fonts:)
        end

        def point_list_value(cursor, state)
          points = []
          until cursor.empty?
            point = point_value(cursor, state)
            return nil unless point

            points << point
          end
          Parameters::PointList.new(points:)
        end

        def extent_value(cursor, state)
          first = point_value(cursor, state)
          second = first && point_value(cursor, state)
          return nil unless second

          Parameters::Extent.new(first_corner: first, second_corner: second)
        end

        def circle_value(cursor, state)
          centre = point_value(cursor, state)
          radius = centre && vdc_value(cursor, state)
          return nil unless radius

          Parameters::Circle.new(centre:, radius:)
        end

        def ellipse_value(cursor, state)
          centre = point_value(cursor, state)
          first = centre && point_value(cursor, state)
          second = first && point_value(cursor, state)
          return nil unless second

          Parameters::Ellipse.new(centre:,
                                  conjugate_diameter_endpoints: [
                                    first, second
                                  ])
        end

        def text_value(cursor, state)
          position = point_value(cursor, state)
          final_flag = position && final_flag_value(cursor, state)
          characters = final_flag && cursor.read_string
          return nil unless characters

          Parameters::Text.new(position:, final_flag:, characters:)
        end

        def restricted_text_value(cursor, state)
          delta_width = vdc_value(cursor, state)
          delta_height = delta_width && vdc_value(cursor, state)
          position = delta_height && point_value(cursor, state)
          final_flag = position && final_flag_value(cursor, state)
          characters = final_flag && cursor.read_string
          return nil unless characters

          Parameters::RestrictedText.new(
            delta_width:, delta_height:, position:, final_flag:, characters:,
          )
        end

        def colour_value(cursor, state)
          mode = state.colour_selection_mode
          return direct_colour_value(state, cursor) if mode == :direct

          index = cursor.read_unsigned(state.colour_index_bits)
          index && Parameters::Colour.new(mode: :indexed, value: index)
        end

        def index_value(cursor, state)
          value = cursor.read_signed(state.index_bits)
          value && Parameters::Index.new(value:)
        end

        def colour_index_value(cursor, state)
          value = cursor.read_unsigned(state.colour_index_bits)
          value && Parameters::Index.new(value:)
        end

        def real_value(cursor, state)
          value = cursor.read_real(state.real_precision)
          value && Parameters::RealValue.new(value:)
        end

        def vdc_value_of(cursor, state)
          value = vdc_value(cursor, state)
          value && Parameters::Vdc.new(value:)
        end

        def size_value(cursor, state, mode)
          value = if mode == :absolute
                    vdc_value(cursor,
                              state)
                  else
                    cursor.read_real(state.real_precision)
                  end
          value && Parameters::Size.new(value:, mode:)
        end

        def point_value(cursor, state)
          x = vdc_value(cursor, state)
          y = x && vdc_value(cursor, state)
          return nil unless y

          Parameters::Point.new(x:, y:)
        end

        def vdc_value(cursor, state)
          return read_real_vdc(cursor, state) if state.vdc_type == :real

          cursor.read_signed(state.vdc_integer_bits)
        end

        def read_real_vdc(cursor, state)
          cursor.read_real(state.vdc_real_precision)
        end

        def final_flag_value(cursor, state)
          value = cursor.read_signed(state.integer_bits)
          value && Catalogue::VOCABULARIES[:final_flags][value]
        end

        def direct_colour_value(state, cursor)
          components = Array.new(DIRECT_COLOUR_COMPONENTS) do
            cursor.read_unsigned(state.colour_bits)
          end
          return nil if components.any?(&:nil?)

          Parameters::Colour.new(mode: :direct, value: components)
        end

        def real_precision_of(form, first, second)
          builder = REAL_FORMS[Catalogue::VOCABULARIES[:real_forms][form]]
          builder&.call(first, second)
        end
      end
    end
  end
end
