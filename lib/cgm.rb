# frozen_string_literal: true

module Cgm
  autoload :VERSION, "cgm/version"

  # Errors
  autoload :Error, "cgm/errors"
  autoload :TruncatedElement, "cgm/errors"
  autoload :BadLength, "cgm/errors"
  autoload :MissingEnd, "cgm/errors"

  # General-purpose value types
  autoload :Precision, "cgm/precision"

  # The binary encoding reader of ISO/IEC 8632-3
  autoload :Binary, "cgm/binary"

  # The typed metafile model
  autoload :Catalogue, "cgm/catalogue"
  autoload :Document, "cgm/document"
  autoload :Element, "cgm/element"
  autoload :Parameters, "cgm/parameters"
  autoload :State, "cgm/state"

  class << self
    # One-shot: binary metafile octets -> +Document+.
    #
    # Parsing never raises for a fault in the metafile; the errors are on
    # the document instead.
    #
    # Example:
    #   document = Cgm.parse(File.binread("drawing.cgm"))
    #   document.valid?          # => true
    #   document.pictures.size   # => 1
    def parse(octets)
      Binary::Parser.new(octets).parse
    end
  end
end
