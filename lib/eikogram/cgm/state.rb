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
      #
      # +apply+ names the transitions one by one instead of reading a table of
      # Procs: a Proc is never shareable, so a worker Ractor could not read the
      # table.
      TRANSITIONS = %i[
        vdc_type
        integer_precision
        index_precision
        colour_precision
        colour_index_precision
        name_precision
        real_precision
        vdc_integer_precision
        vdc_real_precision
        colour_selection_mode
        line_width_spec_mode
        marker_size_spec_mode
        edge_width_spec_mode
        reset_picture
      ].freeze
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

      # The transitions restate the precision rules of the standard one by one,
      # so the branch metrics do not measure this dispatch usefully.
      # rubocop:disable-next Metrics/AbcSize
      # rubocop:disable-next Metrics/MethodLength
      # rubocop:disable-next Metrics/CyclomaticComplexity
      def apply(transition, parameters)
        case transition
        when :vdc_type
          self.vdc_type = parameters.vdc_type
        when :integer_precision
          self.integer_bits = parameters.bits
        when :index_precision
          self.index_bits = parameters.bits
        when :colour_precision
          self.colour_bits = parameters.bits
        when :colour_index_precision
          self.colour_index_bits = parameters.bits
        when :name_precision
          self.name_bits = parameters.bits
        when :real_precision
          self.real_precision = parameters.precision
        when :vdc_integer_precision
          self.vdc_integer_bits = parameters.bits
        when :vdc_real_precision
          self.vdc_real_precision = parameters.precision
        when :colour_selection_mode
          self.colour_selection_mode = parameters.meaning
        when :line_width_spec_mode
          self.line_width_spec_mode = parameters.meaning
        when :marker_size_spec_mode
          self.marker_size_spec_mode = parameters.meaning
        when :edge_width_spec_mode
          self.edge_width_spec_mode = parameters.meaning
        when :reset_picture
          reset_picture!
        else
          raise KeyError, "key not found: #{transition.inspect}"
        end
      end
    end
  end
end
