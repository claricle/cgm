# frozen_string_literal: true

module Eikogram
  module Cgm
    # One element of a parsed metafile. An element carries its position in the
    # element stream, the parameter octets exactly as the metafile holds them,
    # and the full wire image, which makes the serialization of a parsed
    # document a byte-identical round trip.
    #
    # An element parsed from the clear-text encoding (ISO/IEC 8632-4) fills the
    # same fields: +octets+ holds the canonical binary parameter list that the
    # clear-text decoder derived with the precision state in force at the
    # element, +parameters+ holds the typed parameters that the common binary
    # decoder derives from those octets, +wire+ holds the canonical binary
    # framing of the element, and +offset+ is the byte offset of the element
    # mnemonic in the clear-text source. This is what lets a clear-text
    # document feed the same census, picture and validation pipeline as a
    # binary one.
    class Element
      attr_reader :element_class, :identifier, :name, :parameters, :octets,
                  :wire, :offset, :decode_error

      def initialize(element_class:, identifier:, name:, parameters:, octets:,
                     wire:, offset:, decode_error: nil)
        @element_class = element_class
        @identifier = identifier
        @name = name
        @parameters = parameters
        @octets = octets
        @wire = wire
        @offset = offset
        @decode_error = decode_error
      end

      # The human name of the element class, such as "Delimiter".
      def class_name
        Catalogue.class_name(element_class)
      end

      def inspect
        "#<#{self.class.name} #{name} class=#{element_class} " \
          "id=#{identifier} offset=#{offset}>"
      end
    end
  end
end
