# frozen_string_literal: true

module Eikogram
  module Cgm
    autoload :VERSION, "eikogram/cgm/version"

    # Errors
    autoload :Error, "eikogram/cgm/errors"
    autoload :TruncatedElement, "eikogram/cgm/errors"
    autoload :BadLength, "eikogram/cgm/errors"
    autoload :MissingEnd, "eikogram/cgm/errors"
    autoload :ClearTextError, "eikogram/cgm/errors"

    # General-purpose value types
    autoload :Precision, "eikogram/cgm/precision"

    # The binary encoding reader of ISO/IEC 8632-3
    autoload :Binary, "eikogram/cgm/binary"

    # The clear-text encoding reader and writer of ISO/IEC 8632-4
    autoload :ClearText, "eikogram/cgm/cleartext"

    # Profile validation
    autoload :WebCGM, "eikogram/cgm/webcgm"

    # The typed metafile model
    autoload :Catalogue, "eikogram/cgm/catalogue"
    autoload :Document, "eikogram/cgm/document"
    autoload :Element, "eikogram/cgm/element"
    autoload :Parameters, "eikogram/cgm/parameters"
    autoload :State, "eikogram/cgm/state"

    class << self
      # One-shot: binary metafile octets -> +Document+.
      #
      # Parsing never raises for a fault in the metafile; the errors are on
      # the document instead.
      #
      # Example:
      #   document = Eikogram::Cgm.parse(File.binread("drawing.cgm"))
      #   document.valid?          # => true
      #   document.pictures.size   # => 1
      def parse(octets)
        Binary::Parser.new(octets).parse
      end

      # One-shot: clear-text metafile octets (ISO/IEC 8632-4) -> +Document+.
      #
      # Clear text is text, not a binary stream, so a malformed metafile
      # raises {ClearTextError} with the byte offset of the fault instead of
      # returning an error-carrying document.
      #
      # Example:
      #   document = Eikogram::Cgm.parse_cleartext("BEGMF 'p'; ENDMF;")
      #   document.encoding        # => :clear_text
      def parse_cleartext(octets)
        ClearText.parse(octets)
      end
    end
  end
end
