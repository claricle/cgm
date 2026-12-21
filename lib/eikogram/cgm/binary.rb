# frozen_string_literal: true

module Eikogram
  module Cgm
    # The binary encoding of CGM, specified by ISO/IEC 8632-3.
    module Binary
      autoload :Cursor, "eikogram/cgm/binary/cursor"
      autoload :Decoder, "eikogram/cgm/binary/decoder"
      autoload :Framer, "eikogram/cgm/binary/framer"
      autoload :Parser, "eikogram/cgm/binary/parser"
    end
  end
end
