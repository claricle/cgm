# frozen_string_literal: true

module Eikogram
  module Cgm
    # The catalogue of the elements that ISO/IEC 8632-1 defines, keyed by
    # element class and element identifier. The catalogue is built from the
    # data table in {Catalogue::Inventory}; an element that is absent from the
    # table resolves to an untyped specification, which keeps its parameter
    # octets undecoded and carries the generic element name.
    module Catalogue
      autoload :Inventory, "eikogram/cgm/catalogue/inventory"

      CLASS_NAMES = {
        0 => "Delimiter",
        1 => "Metafile descriptor",
        2 => "Picture descriptor",
        3 => "Control",
        4 => "Graphical primitive",
        5 => "Attribute",
        6 => "Escape",
        7 => "External",
      }.freeze

      # The enumerated vocabularies that the decoder maps integer values
      # against.
      VOCABULARIES = {
        vdc_types: { 0 => :integer, 1 => :real }.freeze,
        real_forms: { 0 => :fixed, 1 => :floating }.freeze,
        scaling_modes: { 0 => :abstract, 1 => :metric }.freeze,
        colour_selection_modes: { 0 => :indexed, 1 => :direct }.freeze,
        specification_modes: { 0 => :absolute, 1 => :scaled, 2 => :fractional,
                               3 => :millimetre }.freeze,
        on_off: { 0 => :off, 1 => :on }.freeze,
        coding_announcers: {
          0 => :basic_7_bit, 1 => :basic_8_bit,
          2 => :extended_7_bit, 3 => :extended_8_bit
        }.freeze,
        final_flags: { 0 => :not_final, 1 => :final }.freeze,
        text_precisions: { 0 => :string, 1 => :character, 2 => :stroke }.freeze,
        text_paths: { 0 => :right, 1 => :left, 2 => :up, 3 => :down }.freeze,
        interior_styles: {
          0 => :hollow, 1 => :solid, 2 => :pattern, 3 => :hatch, 4 => :empty,
          5 => :geometric_pattern, 6 => :interpolated
        }.freeze,
      }.freeze

      # The decoding recipe and the state transition of one element.
      class ElementSpec
        attr_reader :name, :kind, :vocabulary, :apply

        def initialize(name, kind, vocabulary: nil, apply: nil)
          @name = name
          @kind = kind
          @vocabulary = vocabulary
          @apply = apply
        end

        def vocabulary_table
          vocabulary && VOCABULARIES.fetch(vocabulary)
        end
      end

      UNTYPED = ElementSpec.new(nil, :raw).freeze

      class << self
        def resolve(element_class, identifier)
          specs.fetch([element_class, identifier], UNTYPED)
        end

        # The name of an element, with a generic fallback for an element that
        # the catalogue does not inventory.
        def name(element_class, identifier)
          spec = resolve(element_class, identifier)
          spec.name || "CLASS #{element_class} ELEMENT #{identifier}"
        end

        def class_name(element_class)
          CLASS_NAMES.fetch(element_class, "Class #{element_class}")
        end

        # The typed specification of every element in the inventory, keyed by
        # element class and element identifier.
        #
        # GLOBAL READ-ONLY: built once, deep-frozen (Ractor.make_shareable) and
        # shared with every Ractor through the SPECS constant. A lazy class
        # ivar memo here would raise Ractor::IsolationError in a worker Ractor.
        def specs
          Eikogram::Cgm.read_only(self, :SPECS) { build_specs }
        end

        private

        def build_specs
          Inventory::ENTRIES.to_h do |entry|
            spec = ElementSpec.new(entry[:name], entry[:kind],
                                   vocabulary: entry[:vocabulary],
                                   apply: entry[:apply])
            [[entry[:class], entry[:id]], spec]
          end
        end
      end
    end
  end
end
