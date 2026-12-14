# frozen_string_literal: true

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
end
