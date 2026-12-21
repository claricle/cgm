# frozen_string_literal: true

module Eikogram
  module Cgm
    # A parsed metafile. The document exposes the elements in stream order, a
    # census over the element classes and identifiers, the picture boundaries,
    # and the errors that parsing found; it never raises for a fault in the
    # metafile. Serializing a parsed document with {#to_binary} reproduces the
    # metafile byte for byte.
    class Document
      include Enumerable

      # One picture of the metafile. +start_index+ and +end_index+ position the
      # picture inside {#elements}, +name+ is the name string of the BEGIN
      # PICTURE element, and +vdc_extent+ is the extent that the picture
      # descriptor declared.
      Picture = Data.define(:name, :start_index, :end_index, :vdc_extent)

      BEGIN_PICTURE = [0, 3].freeze
      VDC_EXTENT = [2, 6].freeze
      END_PICTURE = [0, 5].freeze

      attr_reader :elements, :errors, :encoding

      # +encoding+ is +:binary+ for a document parsed from ISO/IEC 8632-3 and
      # +:clear_text+ for a document parsed from ISO/IEC 8632-4.
      def initialize(elements: [], errors: [], encoding: :binary)
        @elements = elements
        @errors = errors
        @encoding = encoding
      end

      def each(&)
        elements.each(&)
      end

      def empty?
        elements.empty?
      end

      # True when parsing found no fault in the metafile.
      def valid?
        errors.empty?
      end

      # The wire image of every element, which reproduces the parsed metafile
      # byte for byte. A clear-text document serializes to the canonical
      # binary framing of its elements.
      def to_binary
        elements.map(&:wire).join
      end

      # The canonical clear-text serialization (ISO/IEC 8632-4) of the
      # document. Every element is rendered from its parameter octets with
      # the precision state in force at that element, so a binary document
      # and its clear-text round trip render the same element parameters.
      def to_cleartext
        ClearText.serialize(self)
      end

      # The census of the elements, keyed by element class and then by element
      # identifier, with the number of occurrences as the value.
      def census
        elements.each_with_object({}) do |element, counts|
          per_class = (counts[element.element_class] ||= Hash.new(0))
          per_class[element.identifier] += 1
        end
      end

      def pictures
        @pictures ||= scan_pictures
      end

      # The VDC extents of the pictures, in stream order.
      def vdc_extents
        pictures.filter_map(&:vdc_extent)
      end

      # The font names that the FONT LIST elements announce.
      def font_list
        elements.flat_map do |element|
          parameters = element.parameters
          parameters.is_a?(Parameters::FontList) ? parameters.fonts : []
        end
      end

      # The symbol that the CHARACTER CODING ANNOUNCER element announces, such
      # as +:basic_7_bit+.
      def character_coding_announcer
        find_parameter(Parameters::CodingAnnouncer)&.announcer
      end

      # The metafile version that METAFILE VERSION announces.
      def version
        find_parameter(Parameters::Version)&.version
      end

      # The virtual device coordinate type of the metafile, which is
      # +:integer+ unless a VDC TYPE element announces +:real+.
      def vdc_type
        element = elements.reverse.find do |element|
          element.parameters.is_a?(Parameters::VdcType)
        end
        element ? element.parameters.vdc_type : :integer
      end

      private

      def find_parameter(type)
        element = elements.find { |candidate| candidate.parameters.is_a?(type) }
        element&.parameters
      end

      def scan_pictures
        element_indices(BEGIN_PICTURE).map do |start|
          picture_between(start, element_index_after(END_PICTURE, start))
        end
      end

      def picture_between(start, finish)
        Picture.new(
          name: picture_name(elements[start]),
          start_index: start, end_index: finish,
          vdc_extent: extent_between(start, finish)
        )
      end

      def element_indices(key)
        elements.each_index.select { |index| key_of(index) == key }
      end

      def element_index_after(key, start)
        ((start + 1)...elements.size).find { |index| key_of(index) == key }
      end

      def extent_between(start, finish)
        candidates = ((start + 1)...finish).filter_map do |index|
          extent_of(elements[index]) if key_of(index) == VDC_EXTENT
        end
        candidates.first
      end

      def key_of(index)
        element = elements[index]
        [element.element_class, element.identifier]
      end

      def extent_of(element)
        parameters = element.parameters
        parameters if parameters.is_a?(Parameters::Extent)
      end

      def picture_name(element)
        parameters = element.parameters
        parameters.is_a?(Parameters::CharacterString) ? parameters.value : nil
      end
    end
  end
end
