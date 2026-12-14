# frozen_string_literal: true

module Cgm
  # One element of a parsed metafile. An element carries its position in the
  # element stream, the parameter octets exactly as the metafile holds them,
  # and the full wire image, which makes the serialization of a parsed
  # document a byte-identical round trip.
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
