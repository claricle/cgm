# frozen_string_literal: true

module Eikogram
  module Cgm
    # The clear-text encoding of CGM, specified by ISO/IEC 8632-4.
    #
    # A clear-text metafile is a stream of elements: each element starts with
    # a mnemonic element name, carries parameters separated by whitespace or
    # commas, and ends with a SEMICOLON or SLASH element delimiter. Strings
    # are enclosed in matching apostrophes or double quotes (the delimiter is
    # doubled inside the string), numbers are decimal or based integers or
    # decimal reals, points are two VDC numbers optionally grouped in
    # parentheses, and comments are `% ... %`. The standard's null characters
    # (`_` and `$`) are ignored outside strings, and case is insignificant
    # outside strings. This implementation also accepts a `~` line
    # continuation and `~`-escaped delimiters inside strings as a readability
    # extension.
    #
    # The parser uses the same precision machinery as the binary encoding:
    # precision switches change the widths used to build the canonical binary
    # parameter list stored on each element, and the document feeds the same
    # projection and validation pipeline as a binary document.
    module ClearText
      autoload :Names, "eikogram/cgm/cleartext/names"
      autoload :Numbers, "eikogram/cgm/cleartext/numbers"
      autoload :Effects, "eikogram/cgm/cleartext/effects"
      autoload :Lexer, "eikogram/cgm/cleartext/lexer"
      autoload :ElementParser, "eikogram/cgm/cleartext/element_parser"
      autoload :Parser, "eikogram/cgm/cleartext/parser"
      autoload :Serializer, "eikogram/cgm/cleartext/serializer"

      module_function

      # Parse clear-text metafile octets into a Document. Raises
      # ClearTextError with the byte offset of the fault when the text is
      # malformed.
      def parse(octets)
        Parser.new(octets).parse
      end

      # Serialize a document (binary or clear-text) to canonical clear-text
      # octets. Raises ClearTextError when an element has no clear-text name
      # or its binary parameter list cannot be decoded for rendering.
      def serialize(document)
        Serializer.new(document).serialize
      end
    end
  end
end
