# frozen_string_literal: true

module Eikogram
  module Cgm
    module ClearText
      # Applies the precision state transitions that decoded elements carry,
      # mirroring the binary encoding's switchable widths. Every transition is
      # validated with the rules of the standard; +apply+ returns false when a
      # transition is rejected, leaving the state unchanged.
      module Effects
        PRECISION_ATTRIBUTES = {
          integer_precision: :integer_bits,
          index_precision: :index_bits,
          colour_precision: :colour_bits,
          colour_index_precision: :colour_index_bits,
          name_precision: :name_bits,
          vdc_integer_precision: :vdc_integer_bits,
        }.freeze

        SPEC_MODE_ATTRIBUTES = {
          line_width_spec_mode: :line_width_spec_mode,
          marker_size_spec_mode: :marker_size_spec_mode,
          edge_width_spec_mode: :edge_width_spec_mode,
        }.freeze

        module_function

        def apply?(state, effect)
          kind, value = effect
          return reset_picture?(state) if kind == :reset_picture

          apply_state_effect?(state, kind, value)
        end

        def reset_picture?(state)
          state.reset_picture!
          true
        end

        def apply_state_effect?(state, kind, value)
          case kind
          when :vdc_type then apply_mapping?(state, :vdc_type, value,
                                             { 0 => :integer, 1 => :real })
          when :colour_selection_mode
            apply_mapping?(state, :colour_selection_mode, value,
                           { 0 => :indexed, 1 => :direct })
          when :real_precision then assign?(state, :real_precision, value)
          when :vdc_real_precision
            assign?(state, :vdc_real_precision, value)
          else apply_numeric_effect?(state, kind, value)
          end
        end

        def apply_mapping?(state, attribute, value, mapping)
          return false unless mapping.key?(value)

          state.public_send("#{attribute}=", mapping[value])
          true
        end

        def assign?(state, attribute, value)
          state.public_send("#{attribute}=", value)
          true
        end

        def apply_numeric_effect?(state, kind, value)
          if (attribute = PRECISION_ATTRIBUTES[kind])
            return false unless Numbers.precision_bits(value)

            state.public_send("#{attribute}=", value)
            return true
          end
          apply_spec_mode?(state, SPEC_MODE_ATTRIBUTES[kind], value)
        end

        def apply_spec_mode?(state, attribute, value)
          return false unless attribute

          meaning = Catalogue::VOCABULARIES[:specification_modes][value]
          return false unless meaning

          state.public_send("#{attribute}=", meaning)
          true
        end
      end
    end
  end
end
