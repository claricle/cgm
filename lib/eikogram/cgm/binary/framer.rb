# frozen_string_literal: true

module Eikogram
  module Cgm
    module Binary
      # Encodes one element in the framing of ISO/IEC 8632-3: the header word
      # with the class, identifier and short-form length, or the long form
      # with its partition words and continuation bit, and the one null pad
      # octet after every odd-length parameter list. Clear-text elements use
      # this encoder to carry a canonical binary wire image; the decoder of
      # this library accepts the result.
      module Framer
        # The short form holds at most 30 parameter octets; 31 announces the
        # long form.
        SHORT_LIMIT = 30
        LONG_FORM = 31

        # The high bit of a long-form partition length announces a further
        # partition.
        CONTINUATION = 0x8000

        # The largest partition that one long-form length word can carry.
        PARTITION_SIZE = 0x7FFF

        module_function

        def encode(element_class, identifier, data)
          data = data.b
          if data.bytesize <= SHORT_LIMIT
            return short(element_class, identifier,
                         data)
          end

          long(element_class, identifier, data)
        end

        def short(element_class, identifier, data)
          header(element_class, identifier, data.bytesize) + data +
            pad(data.bytesize)
        end

        def long(element_class, identifier, data)
          header(element_class, identifier, LONG_FORM) +
            partitions(data)
        end

        def header(element_class, identifier, length)
          [(element_class << 12) | ((identifier & 0x7F) << 5) | length]
            .pack("n")
        end

        def partitions(data)
          chunks = byte_chunks(data)
          chunks.each_with_index.map do |chunk, index|
            last = index == chunks.size - 1
            [partition_word(chunk, last)].pack("n") + chunk +
              pad(chunk.bytesize)
          end.join
        end

        def partition_word(chunk, last)
          last ? chunk.bytesize : CONTINUATION | chunk.bytesize
        end

        def byte_chunks(data)
          chunks = []
          offset = 0
          while offset < data.bytesize
            chunks << data.byteslice(offset, PARTITION_SIZE)
            offset += PARTITION_SIZE
          end
          chunks
        end

        def pad(length)
          length.odd? ? "\x00".b : "".b
        end
      end
    end
  end
end
