# frozen_string_literal: true

module Eikogram
  module Cgm
    # The base class of every error that this library reports. Parsing never
    # raises: an error is attached to the document instead, so that a caller can
    # inspect the elements that were read before the fault.
    class Error < StandardError
      # The octet offset at which the fault was found.
      attr_reader :offset

      def initialize(message, offset: nil)
        @offset = offset
        super(message)
      end
    end

    # The metafile ends inside an element, either before the two octets of an
    # element header are complete or before the parameter data that the header
    # announces has been read.
    class TruncatedElement < Error; end

    # The octets of a parameter list are inconsistent with the data types that
    # ISO/IEC 8632-1 defines for the element, which happens when a string count
    # overruns the list, when a point list leaves octets over, or when a
    # precision element declares a width that the standard does not admit. The
    # element is retained with its parameter octets undecoded.
    class BadLength < Error; end

    # The element stream ends without an END METAFILE element.
    class MissingEnd < Error; end

    # Every way a clear-text metafile (ISO/IEC 8632-4) can be malformed.
    #
    # +code+ is one of the variant names of the reference implementation's
    # +ClearTextError+ enumeration, in snake case: +:unexpected_end+,
    # +:unexpected_character+, +:unterminated_string+, +:unterminated_comment+,
    # +:missing_element_terminator+, +:unknown_element+, +:invalid_number+,
    # +:missing_parameter+, +:too_many_parameters+, +:wrong_parameters+,
    # +:omitted_parameter+, +:unknown_enum_value+, +:value_out_of_range+,
    # +:unsupported_precision+ and +:malformed_binary_parameters+.
    #
    # +offset+ is the byte offset at which the fault was detected, and
    # +details+ holds the variant's fields (such as +:character+, +:element+,
    # +:detail+, +:value+, +:vocabulary+, +:text+, +:name+ and +:needed+).
    # The message always names the byte offset.
    class ClearTextError < Error
      attr_reader :code, :details

      def initialize(code, message, offset:, details: {})
        @code = code
        @details = details
        super(message, offset: offset)
      end

      def kind
        code
      end

      def character = details[:character]
      def element = details[:element]
      def detail = details[:detail]
      def value = details[:value]
      def vocabulary = details[:vocabulary]
      def text = details[:text]
      def name = details[:name]
      def needed = details[:needed]

      # Build a clear-text error of the given variant with its byte offset
      # and the fields of the variant, and format the message with the
      # offset included.
      def self.build(code, offset, **details)
        message = format_message(code, offset, details)
        new(code, message, offset: offset, details: details)
      end

      class << self
        private

        def format_message(code, offset, details)
          case code
          when :unexpected_end
            "unexpected end of clear text at byte #{offset}, needed " \
            "#{details[:needed]}"
          when :unexpected_character
            "unexpected character #{details[:character].inspect} at byte " \
            "#{offset}"
          when :unterminated_string
            "unterminated string starting at byte #{offset}"
          when :unterminated_comment
            "unterminated comment starting at byte #{offset}"
          when :missing_element_terminator
            "element #{details[:element]} starting at byte #{offset} has no " \
            "';' or '/' terminator"
          when :unknown_element
            "unknown clear-text element #{details[:name]} at byte #{offset}"
          when :invalid_number
            "invalid number #{details[:text].inspect} at byte #{offset}"
          when :missing_parameter
            "#{details[:element]} is missing a parameter at byte #{offset}"
          when :too_many_parameters
            "#{details[:element]} has an unexpected extra parameter at byte " \
            "#{offset}"
          when :wrong_parameters
            "#{details[:element]} has invalid parameters at byte #{offset}: " \
            "#{details[:detail]}"
          when :omitted_parameter
            "an omitted parameter is not supported at byte #{offset}"
          when :unknown_enum_value
            "unknown #{details[:vocabulary]} value " \
            "#{details[:value].inspect} at byte #{offset}"
          when :value_out_of_range
            "value out of range at byte #{offset}: #{details[:detail]}"
          when :unsupported_precision
            "unsupported precision #{details[:value]} at byte #{offset}"
          when :malformed_binary_parameters
            "cannot serialize parameters at byte #{offset}: " \
            "#{details[:detail]}"
          else
            "clear-text fault at byte #{offset}"
          end
        end
      end
    end
  end
end
