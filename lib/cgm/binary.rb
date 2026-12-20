# frozen_string_literal: true

module Cgm
  # The binary encoding of CGM, specified by ISO/IEC 8632-3.
  module Binary
    autoload :Cursor, "cgm/binary/cursor"
    autoload :Decoder, "cgm/binary/decoder"
    autoload :Framer, "cgm/binary/framer"
    autoload :Parser, "cgm/binary/parser"
  end
end
