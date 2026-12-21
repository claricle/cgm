# frozen_string_literal: true

module Eikogram
  module Cgm
    module Binary
      # Parses the element stream of a binary metafile. The parser never raises
      # for a fault in the metafile: a framing fault stops the walk and becomes
      # a typed error on the document, and a parameter list that does not match
      # the data types of its element leaves the element in place with its
      # octets undecoded.
      class Parser
        # The short form of a parameter list length is at most 30 octets; the
        # value 31 introduces the long form.
        LONG_FORM = 31

        # The high bit of a long-form partition length announces a further
        # partition.
        CONTINUATION = 0x8000

        # The low bits of a long-form partition length hold the octet count.
        PARTITION_LENGTH = 0x7FFF

        END_METAFILE = [0, 2].freeze

        # The internal signal that the element stream cannot continue. It never
        # escapes {#parse}.
        class FramingError < StandardError
          attr_reader :cgm_error

          def initialize(cgm_error)
            @cgm_error = cgm_error
            super(cgm_error.message)
          end
        end
        private_constant :FramingError

        # The elements and the errors that the walk over one metafile collects.
        class Sequence
          attr_reader :elements, :errors

          def initialize
            @elements = []
            @errors = []
          end

          def add(element)
            elements << element
            errors << element.decode_error if element.decode_error
          end

          def add_error(error)
            errors << error
          end

          def ended?
            elements.any? do |element|
              [element.element_class, element.identifier] == END_METAFILE
            end
          end
        end

        # One framed element: its position, its class and identifier, the
        # parameter octets of all of its partitions, and the full wire length.
        Frame = Data.define(:offset, :element_class, :identifier, :data, :total)

        def initialize(octets)
          @octets = octets.b
          @size = @octets.bytesize
        end

        def parse
          sequence = Sequence.new
          walk(sequence)
          sequence.add_error(missing_end) unless sequence.ended?
          Document.new(elements: sequence.elements, errors: sequence.errors)
        end

        private

        def walk(sequence)
          state = State.defaults
          offset = 0
          while offset < @size
            offset = step(state, offset, sequence)
            break unless offset
          end
        end

        def step(state, offset, sequence)
          element, next_offset = read_element(state, offset)
          sequence.add(element)
          next_offset
        rescue FramingError => e
          sequence.add_error(e.cgm_error)
          nil
        end

        def read_element(state, offset)
          frame = frame_element(offset)
          [build_element(state, frame), frame.offset + frame.total]
        end

        def build_element(state, frame)
          spec = Catalogue.resolve(frame.element_class, frame.identifier)
          parameters = Decoder.decode(spec, frame.data, state)
          state.apply(spec.apply, parameters) if parameters && spec.apply
          element_from(frame, parameters)
        end

        def element_from(frame, parameters)
          Element.new(
            element_class: frame.element_class, identifier: frame.identifier,
            name: Catalogue.name(frame.element_class, frame.identifier),
            parameters: parameters || Parameters::Raw.new(octets: frame.data),
            octets: frame.data,
            wire: @octets.byteslice(frame.offset, frame.total),
            offset: frame.offset,
            decode_error: parameters ? nil : bad_length(frame)
          )
        end

        # The header word of an element carries the class in bits 15 to 12, the
        # identifier in bits 11 to 5, and the short-form length in bits 4 to 0.
        def frame_element(offset)
          word = word_at(offset)
          framing_error(offset, "the element header is incomplete") unless word
          element_class = word >> 12
          identifier = (word >> 5) & 0x7F
          length = word & 0x1F
          if length == LONG_FORM
            return long_frame(offset, element_class, identifier)
          end

          short_frame(offset, element_class, identifier, length)
        end

        def short_frame(offset, element_class, identifier, length)
          data = bytes_at(offset + 2, length)
          framing_error(offset, "the parameter data is incomplete") unless data
          total = short_total(length)
          missing_pad(offset, offset + total)
          Frame.new(offset:, element_class:, identifier:, data:, total:)
        end

        def short_total(length)
          2 + length + (length.odd? ? 1 : 0)
        end

        def long_frame(offset, element_class, identifier)
          partitions, position = read_partitions(offset)
          Frame.new(offset:, element_class:, identifier:, data: partitions.join,
                    total: position - offset)
        end

        # A long-form element continues with one or more partitions, each of
        # which carries its own length word and, for an odd length, one null
        # padding octet. The parameter list is the concatenation of the
        # partitions without their padding.
        def read_partitions(offset)
          partitions = []
          position = offset + 2
          loop do
            data, position, more = read_partition(offset, position)
            partitions << data
            break unless more
          end
          [partitions, position]
        end

        def read_partition(offset, position)
          w = word_at(position)
          framing_error(offset, "the partition length is incomplete") unless w
          length = w & PARTITION_LENGTH
          data = bytes_at(position + 2, length)
          framing_error(offset, "the parameter data is incomplete") unless data
          next_position = partition_end(position, length)
          missing_pad(offset, next_position)
          [data, next_position, w.anybits?(CONTINUATION)]
        end

        def partition_end(position, length)
          position + 2 + length + (length.odd? ? 1 : 0)
        end

        # The offset is the start of the element; the position is where the
        # element would continue, which must not run past the metafile.
        def missing_pad(offset, position)
          return unless position > @size

          framing_error(offset, "the padding octet is missing")
        end

        def bytes_at(position, length)
          return "".b if length.zero?
          return nil if position + length > @size

          @octets.byteslice(position, length)
        end

        def word_at(position)
          return nil if position + 2 > @size

          @octets.byteslice(position, 2).unpack1("n")
        end

        def framing_error(offset, detail)
          error = TruncatedElement.new(
            "the metafile ends at octet #{offset} where #{detail}",
            offset: offset,
          )
          raise FramingError, error
        end

        def bad_length(frame)
          name = Catalogue.name(frame.element_class, frame.identifier)
          message = "the parameter list of #{name} " \
                    "does not match its data types"
          BadLength.new(message, offset: frame.offset)
        end

        def missing_end
          MissingEnd.new("the element stream ends without an END METAFILE",
                         offset: @size)
        end
      end
    end
  end
end
