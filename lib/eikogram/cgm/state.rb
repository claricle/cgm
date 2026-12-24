# frozen_string_literal: true

module Eikogram
  module Cgm
    # The parser state that decides how many octets each parameter type
    # occupies. The standard fixes the defaults at the start of a metafile, the
    # metafile descriptor elements change the widths that last for the whole
    # metafile, and the picture descriptor and control elements take their
    # defaults again at every BEGIN PICTURE.
    class State
      DEFAULT_INTEGER_BITS = 16
      DEFAULT_INDEX_BITS = 16
      DEFAULT_COLOUR_BITS = 8
      DEFAULT_COLOUR_INDEX_BITS = 8
      DEFAULT_NAME_BITS = 16
      DEFAULT_VDC_INTEGER_BITS = 16
      DEFAULT_REAL = Precision::Real.fixed(16, 16).freeze

      # The state changes that the typed elements carry out after their
      # parameters have been decoded. A transition is applied only when the
      # element decoded cleanly, so a precision element that declares a width
      # the standard does not admit leaves the state unchanged.
      TRANSITIONS = {
        vdc_type: ->(state, params) { state.vdc_type = params.vdc_type },
        integer_precision: ->(state, params) {
          state.integer_bits = params.bits
        },
        index_precision: ->(state, params) { state.index_bits = params.bits },
        colour_precision: ->(state, params) { state.colour_bits = params.bits },
        colour_index_precision: ->(state, params) {
          state.colour_index_bits = params.bits
        },
        name_precision: ->(state, params) { state.name_bits = params.bits },
        real_precision: ->(state, params) {
          state.real_precision = params.precision
        },
        vdc_integer_precision: ->(state, params) {
          state.vdc_integer_bits = params.bits
        },
        vdc_real_precision: ->(state, params) {
          state.vdc_real_precision = params.precision
        },
        colour_selection_mode: ->(state, params) {
          state.colour_selection_mode = params.meaning
        },
        line_width_spec_mode: ->(state, params) {
          state.line_width_spec_mode = params.meaning
        },
        marker_size_spec_mode: ->(state, params) {
          state.marker_size_spec_mode = params.meaning
        },
        edge_width_spec_mode: ->(state, params) {
          state.edge_width_spec_mode = params.meaning
        },
        reset_picture: ->(state, _params) { state.reset_picture! },
      }.freeze
      attr_accessor(
        :integer_bits, :index_bits, :colour_bits, :colour_index_bits,
        :name_bits, :vdc_integer_bits, :real_precision, :vdc_real_precision,
        :vdc_type, :colour_selection_mode, :line_width_spec_mode,
        :marker_size_spec_mode, :edge_width_spec_mode
      )

      # The state at the start of a metafile, as the standard fixes it.
      DEFAULTS = {
        integer_bits: DEFAULT_INTEGER_BITS,
        index_bits: DEFAULT_INDEX_BITS,
        colour_bits: DEFAULT_COLOUR_BITS,
        colour_index_bits: DEFAULT_COLOUR_INDEX_BITS,
        name_bits: DEFAULT_NAME_BITS,
        vdc_integer_bits: DEFAULT_VDC_INTEGER_BITS,
        real_precision: DEFAULT_REAL,
        vdc_real_precision: DEFAULT_REAL,
        vdc_type: :integer,
        colour_selection_mode: :indexed,
        line_width_spec_mode: :scaled,
        marker_size_spec_mode: :scaled,
        edge_width_spec_mode: :scaled,
      }.freeze

      # The picture descriptor and control widths that take their defaults
      # again at every BEGIN PICTURE. The metafile descriptor widths are
      # deliberately absent from this reset.
      PICTURE_DEFAULTS = {
        vdc_integer_bits: DEFAULT_VDC_INTEGER_BITS,
        vdc_real_precision: DEFAULT_REAL,
        colour_selection_mode: :indexed,
        line_width_spec_mode: :scaled,
        marker_size_spec_mode: :scaled,
        edge_width_spec_mode: :scaled,
      }.freeze

      def self.defaults
        new(**DEFAULTS)
      end

      def initialize(**attributes)
        DEFAULTS.merge(attributes).each do |name, value|
          public_send("#{name}=", value)
        end
      end

      def reset_picture!
        PICTURE_DEFAULTS.each { |name, value| public_send("#{name}=", value) }
      end

      def apply(transition, parameters)
        TRANSITIONS.fetch(transition).call(self, parameters)
      end
    end
  end
end
