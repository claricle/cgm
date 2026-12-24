# frozen_string_literal: true

module Eikogram
  module Cgm
    # WebCGM 2.1 profile validation over the parsed CGM element model.
    #
    # WebCGM 2.1 is a profile of ISO/IEC 8632:1999. The validator walks a
    # Document and reports typed Diagnostics for the profile's rules: the
    # binary encoding only, the permitted element set (no segments, no bundle
    # indices or representation tables, no unrestricted TEXT, no GDP, no
    # device viewport, no external/message elements), the required delimiters
    # and descriptors, a single picture, version restrictions (v1 to v4), the
    # metric scaling mode, the basic 8-bit character coding announcer, the
    # metafile description's ProfileId, ProfileEd and ColourClass keywords,
    # non-zero VDC extents and clip rectangles, the permitted precision
    # values, and the font/character-set list requirements when graphical text
    # is present.
    module WebCGM
      # The typed codes of the profile diagnostics, as snake-case Symbols.
      module DiagnosticCode
        NON_BINARY_ENCODING = :non_binary_encoding
        MISSING_BEGIN_METAFILE = :missing_begin_metafile
        MISSING_END_METAFILE = :missing_end_metafile
        MISSING_METAFILE_VERSION = :missing_metafile_version
        UNSUPPORTED_METAFILE_VERSION = :unsupported_metafile_version
        MISSING_METAFILE_DESCRIPTION = :missing_metafile_description
        DUPLICATE_ELEMENT = :duplicate_element
        MISSING_PROFILE_ID = :missing_profile_id
        MISSING_PROFILE_EDITION = :missing_profile_edition
        MISSING_COLOUR_CLASS = :missing_colour_class
        MISSING_METAFILE_ELEMENT_LIST = :missing_metafile_element_list
        MISSING_CHARACTER_CODING_ANNOUNCER =
          :missing_character_coding_announcer
        INVALID_CHARACTER_CODING_ANNOUNCER =
          :invalid_character_coding_announcer
        MISSING_SCALING_MODE = :missing_scaling_mode
        INVALID_SCALING_MODE = :invalid_scaling_mode
        MISSING_BEGIN_PICTURE = :missing_begin_picture
        MULTIPLE_PICTURES = :multiple_pictures
        MISSING_BEGIN_PICTURE_BODY = :missing_begin_picture_body
        MISSING_END_PICTURE = :missing_end_picture
        PICTURE_STRUCTURE = :picture_structure
        PROHIBITED_ELEMENT = :prohibited_element
        ELEMENT_REQUIRES_VERSION = :element_requires_version
        UNKNOWN_ELEMENT = :unknown_element
        INVALID_VDC_EXTENT = :invalid_vdc_extent
        INVALID_CLIP_RECTANGLE = :invalid_clip_rectangle
        INVALID_PRECISION = :invalid_precision
        PROHIBITED_INTERIOR_STYLE = :prohibited_interior_style
        MISSING_FONT_LIST = :missing_font_list
        MISSING_CHARACTER_SET_LIST = :missing_character_set_list
        ALL = [
          NON_BINARY_ENCODING, MISSING_BEGIN_METAFILE, MISSING_END_METAFILE,
          MISSING_METAFILE_VERSION, UNSUPPORTED_METAFILE_VERSION,
          MISSING_METAFILE_DESCRIPTION, DUPLICATE_ELEMENT, MISSING_PROFILE_ID,
          MISSING_PROFILE_EDITION, MISSING_COLOUR_CLASS,
          MISSING_METAFILE_ELEMENT_LIST, MISSING_CHARACTER_CODING_ANNOUNCER,
          INVALID_CHARACTER_CODING_ANNOUNCER, MISSING_SCALING_MODE,
          INVALID_SCALING_MODE, MISSING_BEGIN_PICTURE, MULTIPLE_PICTURES,
          MISSING_BEGIN_PICTURE_BODY, MISSING_END_PICTURE, PICTURE_STRUCTURE,
          PROHIBITED_ELEMENT, ELEMENT_REQUIRES_VERSION, UNKNOWN_ELEMENT,
          INVALID_VDC_EXTENT, INVALID_CLIP_RECTANGLE, INVALID_PRECISION,
          PROHIBITED_INTERIOR_STYLE, MISSING_FONT_LIST,
          MISSING_CHARACTER_SET_LIST
        ].freeze

        module_function

        # Normalize a diagnostic code spelling to its snake-case Symbol.
        def normalize(code)
          code.to_s
            .gsub(/([a-z\d])([A-Z])/, '\1_\2')
            .downcase
            .to_sym
        end
      end

      # One typed WebCGM profile diagnostic with the byte offset of the
      # offending element (or 0 for document-level findings).
      Diagnostic = Data.define(:code, :severity, :offset, :message) do
        def to_s
          "#{severity} at byte #{offset}: #{message}"
        end
      end

      # The validation result: every diagnostic in stream order.
      class ValidationReport
        attr_reader :diagnostics

        def initialize(diagnostics: [])
          @diagnostics = diagnostics
        end

        # Whether the document conforms: no error-severity diagnostics.
        def valid?
          @diagnostics.none? { |diagnostic| diagnostic.severity == :error }
        end

        def empty?
          @diagnostics.empty?
        end

        def has_code?(code)
          wanted = DiagnosticCode.normalize(code)
          @diagnostics.any? do |diagnostic|
            DiagnosticCode.normalize(diagnostic.code) == wanted
          end
        end

        # Record one error-severity diagnostic.
        def error(code, offset, message)
          @diagnostics << Diagnostic.new(
            code: code, severity: :error, offset: offset, message: message,
          )
        end

        def to_s
          return "WebCGM 2.1 profile: no diagnostics" if @diagnostics.empty?

          @diagnostics.join("\n")
        end
      end

      # Alias for the report type.
      Report = ValidationReport

      # Validate a document against the WebCGM 2.1 profile.
      def self.validate(document)
        Validator.new(document).validate
      end

      # Walks one document and collects the profile diagnostics.
      class Validator
        # Elements WebCGM 2.1 prohibits, by class and identifier.
        PROHIBITED = [
          [0, 6], [0, 7],
          [1, 16], [1, 18], [1, 20], [1, 22], [1, 23], [1, 24],
          [2, 8], [2, 9], [2, 10], [2, 11], [2, 12], [2, 13], [2, 14],
          [2, 15],
          [3, 7], [3, 8], [3, 9], [3, 11], [3, 12],
          [4, 4], [4, 10],
          [5, 1], [5, 5], [5, 9], [5, 21], [5, 26],
          [7, 1], [7, 2]
        ].freeze

        # The minimum metafile version each element requires.
        REQUIRED_VERSIONS = {
          [0, 6] => 2, [0, 7] => 2, [0, 8] => 2, [0, 9] => 2,
          [1, 16] => 2, [1, 17] => 2, [1, 18] => 2,
          [2, 8] => 2, [2, 9] => 2, [2, 10] => 2, [2, 11] => 2,
          [2, 12] => 2, [2, 13] => 2, [2, 14] => 2, [2, 15] => 2,
          [3, 7] => 2, [3, 8] => 2, [3, 9] => 2, [3, 10] => 2,
          [3, 11] => 2, [3, 12] => 2,
          [0, 12] => 3, [0, 13] => 3, [0, 14] => 3, [0, 15] => 3,
          [1, 19] => 3, [1, 20] => 3, [1, 21] => 3, [1, 22] => 3,
          [1, 23] => 3,
          [2, 16] => 3, [2, 17] => 3,
          [1, 24] => 4
        }.freeze

        # GLOBAL READ-ONLY: the profile tables are deep-frozen once here —
        # Ractor.make_shareable freezes in place — so that a worker Ractor can
        # validate a document too.
        [PROHIBITED, REQUIRED_VERSIONS].each do |table|
          Ractor.make_shareable(table)
        end

        def initialize(document)
          @document = document
          @report = ValidationReport.new
          @state = State.defaults
          @elements = document.elements
          reset_scan
        end

        def validate
          check_encoding
          return validate_empty if @elements.empty?

          @elements.each_with_index do |element, index|
            validate_element(element, index)
          end
          validate_required
          @report
        end

        private

        def reset_scan
          @version = nil
          @seen = { version: 0, description: 0, scaling: 0, charcoding: 0,
                    mflist: 0 }
          @seen_font_list = false
          @seen_charset_list = false
          @has_text = false
          @begin_metafile = false
          @end_metafile = false
          @picture_count = 0
          @body_count = 0
          @end_picture_count = 0
          @in_picture = false
          @in_body = false
        end

        def check_encoding
          return if @document.encoding == :binary

          @report.error(
            DiagnosticCode::NON_BINARY_ENCODING, 0,
            "WebCGM 2.1 limits conforming interchange to the binary encoding"
          )
        end

        def validate_empty
          @report.error(
            DiagnosticCode::MISSING_BEGIN_METAFILE, 0,
            "the metafile has no BEGIN METAFILE element"
          )
          @report.error(
            DiagnosticCode::MISSING_END_METAFILE, 0,
            "the metafile has no END METAFILE element"
          )
          @report
        end

        def validate_element(element, index)
          @element = element
          @offset = element.offset
          spec = Catalogue.resolve(element.element_class, element.identifier)
          return unknown_element(element) if spec.equal?(Catalogue::UNTYPED)

          @name = spec.name
          check_prohibited(element)
          check_required_version(element)
          check_delimiter(element, index)
          check_primitive_placement(element)
          validate_rules(element)
          @state.reset_picture! if key(element) == [0, 3]
        end

        def key(element)
          [element.element_class, element.identifier]
        end

        def unknown_element(element)
          @report.error(
            DiagnosticCode::UNKNOWN_ELEMENT, @offset,
            "element class #{element.element_class} identifier " \
            "#{element.identifier} is not in the ISO/IEC 8632-1 inventory"
          )
        end

        def check_prohibited(element)
          return unless PROHIBITED.include?(key(element))

          @report.error(
            DiagnosticCode::PROHIBITED_ELEMENT, @offset,
            "#{@name} is prohibited by the WebCGM 2.1 profile"
          )
        end

        def check_required_version(element)
          required = REQUIRED_VERSIONS[key(element)]
          return unless required && @version && required > @version

          @report.error(
            DiagnosticCode::ELEMENT_REQUIRES_VERSION, @offset,
            "#{@name} requires metafile version #{required}, " \
            "but the metafile declares version #{@version}"
          )
        end

        def check_delimiter(element, index)
          case key(element)
          when [0, 1] then begin_metafile(index)
          when [0, 2] then end_metafile(index)
          when [0, 3] then begin_picture
          when [0, 4] then begin_picture_body
          when [0, 5] then end_picture
          end
        end

        def begin_metafile(index)
          unless index.zero?
            @report.error(
              DiagnosticCode::PICTURE_STRUCTURE, @offset,
              "BEGIN METAFILE is not the first element"
            )
          end
          @begin_metafile = true
        end

        def end_metafile(index)
          unless index + 1 == @elements.size
            @report.error(
              DiagnosticCode::PICTURE_STRUCTURE, @offset,
              "END METAFILE is not the last element"
            )
          end
          @end_metafile = true
        end

        def begin_picture
          @picture_count += 1
          if @picture_count == 1
            @in_picture = true
          else
            @report.error(
              DiagnosticCode::MULTIPLE_PICTURES, @offset,
              "WebCGM 2.1 permits exactly one picture per metafile"
            )
          end
        end

        def begin_picture_body
          @body_count += 1
          unless @in_picture
            @report.error(
              DiagnosticCode::PICTURE_STRUCTURE, @offset,
              "BEGIN PICTURE BODY appears outside a picture"
            )
          end
          if @body_count > 1
            @report.error(
              DiagnosticCode::DUPLICATE_ELEMENT, @offset,
              "BEGIN PICTURE BODY appears more than once"
            )
          end
          @in_body = @in_picture
        end

        def end_picture
          @end_picture_count += 1
          unless @in_picture
            @report.error(
              DiagnosticCode::PICTURE_STRUCTURE, @offset,
              "END PICTURE appears without an open picture"
            )
          end
          @in_picture = false
          @in_body = false
        end

        def check_primitive_placement(element)
          return unless element.element_class == 4 && !@in_body

          @report.error(
            DiagnosticCode::PICTURE_STRUCTURE, @offset,
            "#{@name} appears outside BEGIN PICTURE BODY"
          )
        end

        def validate_rules(element)
          cursor = ClearText::Numbers::BinCursor.new(element.octets,
                                                     element.offset)
          case element.element_class
          when 1 then validate_metafile_descriptor(element, cursor)
          when 2 then validate_picture_descriptor(element, cursor)
          when 3 then validate_control(element, cursor)
          when 4 then validate_primitive(element)
          when 5 then validate_attribute(element, cursor)
          end
        end

        # rubocop:disable-next Metrics/MethodLength, Metrics/CyclomaticComplexity
        def validate_metafile_descriptor(element, cursor)
          case element.identifier
          when 1 then validate_metafile_version(cursor)
          when 2 then validate_metafile_description(cursor)
          when 3 then validate_vdc_type(cursor)
          when 4 then validate_integer_precision(cursor)
          when 5 then read_real_precision(cursor, false)
          when 6 then validate_index_precision(cursor)
          when 7 then validate_colour_precision(cursor)
          when 11 then validate_metafile_element_list
          when 13 then @seen_font_list = true
          when 14 then @seen_charset_list = true
          when 15 then validate_character_coding(cursor)
          when 16 then validate_name_precision(cursor)
          end
        end

        def validate_metafile_version(cursor)
          @seen[:version] += 1
          duplicate_metafile_version if @seen[:version] > 1
          value = read_signed(cursor, @state.integer_bits, "version")
          return if value.nil?

          @version = value
          return if (1..4).cover?(value)

          @report.error(
            DiagnosticCode::UNSUPPORTED_METAFILE_VERSION, @offset,
            "WebCGM 2.1 permits metafile versions 1 to 4; found #{value}"
          )
        end

        def duplicate_metafile_version
          @report.error(
            DiagnosticCode::DUPLICATE_ELEMENT, @offset,
            "METAFILE VERSION appears more than once"
          )
        end

        def validate_metafile_description(cursor)
          @seen[:description] += 1
          duplicate_description if @seen[:description] > 1
          bytes = read_string(cursor, "description")
          return if bytes.nil?

          text = description_text(bytes)
          validate_description_keywords(text)
        end

        def duplicate_description
          @report.error(
            DiagnosticCode::DUPLICATE_ELEMENT, @offset,
            "METAFILE DESCRIPTION appears more than once"
          )
        end

        def description_text(bytes)
          bytes.dup.force_encoding(Encoding::UTF_8).scrub.downcase
        end

        def validate_description_keywords(text)
          unless text.include?("profileid:webcgm")
            @report.error(
              DiagnosticCode::MISSING_PROFILE_ID, @offset,
              "METAFILE DESCRIPTION lacks the ProfileId:WebCGM keyword"
            )
          end
          validate_profile_edition(text)
          validate_colour_class(text)
        end

        def validate_profile_edition(text)
          return if text.include?("profileed:2.1")

          @report.error(
            DiagnosticCode::MISSING_PROFILE_EDITION, @offset,
            "METAFILE DESCRIPTION lacks the ProfileEd:2.1 keyword"
          )
        end

        def validate_colour_class(text)
          return if colour_class?(text)

          @report.error(
            DiagnosticCode::MISSING_COLOUR_CLASS, @offset,
            "METAFILE DESCRIPTION lacks a ColourClass keyword (colour or " \
            "monochrome)"
          )
        end

        def colour_class?(text)
          ["colourclass:colour", "colourclass:monochrome",
           "colorclass:colour", "colorclass:monochrome"].any? do |keyword|
            text.include?(keyword)
          end
        end

        def validate_vdc_type(cursor)
          value = read_signed(cursor, @state.integer_bits, "VDC type")
          return if value.nil?

          @state.vdc_type = { 0 => :integer, 1 => :real }.fetch(value, nil) ||
            @state.vdc_type
        end

        def validate_integer_precision(cursor)
          value = read_signed(cursor, @state.integer_bits, "integer precision")
          return if value.nil?

          unless [16, 32].include?(value)
            @report.error(
              DiagnosticCode::INVALID_PRECISION, @offset,
              "INTEGER PRECISION #{value} is not permitted in WebCGM binary " \
              "metafiles (16 or 32)"
            )
          end
          bits = precision_bits(value)
          @state.integer_bits = bits if bits
        end

        def validate_index_precision(cursor)
          value = read_signed(cursor, @state.integer_bits, "index precision")
          return if value.nil?

          unless value == 16
            @report.error(
              DiagnosticCode::INVALID_PRECISION, @offset,
              "INDEX PRECISION #{value} is not permitted in WebCGM binary " \
              "metafiles (16)"
            )
          end
          bits = precision_bits(value)
          @state.index_bits = bits if bits
        end

        def validate_colour_precision(cursor)
          value = read_signed(cursor, @state.integer_bits, "colour precision")
          return if value.nil?

          unless [8, 16].include?(value)
            @report.error(
              DiagnosticCode::INVALID_PRECISION, @offset,
              "COLOUR PRECISION #{value} is not permitted in WebCGM binary " \
              "metafiles (8 or 16)"
            )
          end
          bits = precision_bits(value)
          @state.colour_bits = bits if bits
        end

        def validate_character_coding(cursor)
          @seen[:charcoding] += 1
          duplicate_character_coding if @seen[:charcoding] > 1
          value = read_signed(cursor, @state.integer_bits, "character coding")
          return if value.nil? || value == 1

          @report.error(
            DiagnosticCode::INVALID_CHARACTER_CODING_ANNOUNCER, @offset,
            "CHARACTER CODING ANNOUNCER shall be basic 8-bit (1); " \
            "found #{value}"
          )
        end

        def duplicate_character_coding
          @report.error(
            DiagnosticCode::DUPLICATE_ELEMENT, @offset,
            "CHARACTER CODING ANNOUNCER appears more than once"
          )
        end

        def validate_name_precision(cursor)
          value = read_signed(cursor, @state.integer_bits, "name precision")
          return if value.nil?

          bits = precision_bits(value)
          @state.name_bits = bits if bits
        end

        def validate_metafile_element_list
          @seen[:mflist] += 1
          return unless @seen[:mflist] > 1

          @report.error(
            DiagnosticCode::DUPLICATE_ELEMENT, @offset,
            "METAFILE ELEMENT LIST appears more than once"
          )
        end

        # rubocop:disable-next Metrics/MethodLength, Metrics/CyclomaticComplexity
        def validate_picture_descriptor(element, cursor)
          case element.identifier
          when 1 then validate_scaling_mode(cursor)
          when 2 then validate_colour_selection_mode(cursor)
          when 3, 4, 5 then validate_specification_mode(element, cursor)
          when 6 then validate_vdc_extent(element)
          end
        end

        def validate_scaling_mode(cursor)
          @seen[:scaling] += 1
          duplicate_scaling_mode if @seen[:scaling] > 1
          mode = read_signed(cursor, @state.integer_bits, "scaling mode")
          return if mode.nil? || mode == 1

          @report.error(
            DiagnosticCode::INVALID_SCALING_MODE, @offset,
            "SCALING MODE shall be metric (1); found #{mode}"
          )
        end

        def duplicate_scaling_mode
          @report.error(
            DiagnosticCode::DUPLICATE_ELEMENT, @offset,
            "SCALING MODE appears more than once"
          )
        end

        def validate_colour_selection_mode(cursor)
          value = read_signed(cursor, @state.integer_bits,
                              "colour selection mode")
          return if value.nil?

          mapping = { 0 => :indexed, 1 => :direct }
          @state.colour_selection_mode = mapping[value] if mapping.key?(value)
        end

        def validate_specification_mode(element, cursor)
          value = read_signed(cursor, @state.integer_bits,
                              "width specification mode")
          return if value.nil?

          meaning = Catalogue::VOCABULARIES[:specification_modes][value]
          return unless meaning

          assign_specification_mode(element.identifier, meaning)
        end

        def assign_specification_mode(identifier, meaning)
          case identifier
          when 3 then @state.line_width_spec_mode = meaning
          when 4 then @state.marker_size_spec_mode = meaning
          else @state.edge_width_spec_mode = meaning
          end
        end

        def validate_vdc_extent(element)
          extent = read_extent(element.octets)
          return unless extent && zero_area?(extent)

          @report.error(
            DiagnosticCode::INVALID_VDC_EXTENT, @offset,
            "a zero-area VDC EXTENT is prohibited"
          )
        end

        # rubocop:disable-next Metrics/MethodLength
        def validate_control(element, cursor)
          case element.identifier
          when 1 then validate_vdc_integer_precision(cursor)
          when 2 then read_real_precision(cursor, true)
          when 5 then validate_clip_rectangle(element)
          end
        end

        def validate_vdc_integer_precision(cursor)
          value = read_signed(cursor, @state.integer_bits,
                              "VDC integer precision")
          return if value.nil?

          unless [16, 32].include?(value)
            @report.error(
              DiagnosticCode::INVALID_PRECISION, @offset,
              "VDC INTEGER PRECISION #{value} is not permitted in WebCGM " \
              "binary metafiles (16 or 32)"
            )
          end
          bits = precision_bits(value)
          @state.vdc_integer_bits = bits if bits
        end

        def validate_clip_rectangle(element)
          extent = read_extent(element.octets)
          return unless extent && zero_area?(extent)

          @report.error(
            DiagnosticCode::INVALID_CLIP_RECTANGLE, @offset,
            "a zero-area CLIP RECTANGLE is prohibited"
          )
        end

        def validate_primitive(element)
          @has_text = true if [4, 5, 6].include?(element.identifier)
        end

        def validate_attribute(element, cursor)
          return unless element.identifier == 22

          value = read_signed(cursor, @state.integer_bits, "interior style")
          return unless value == 5

          @report.error(
            DiagnosticCode::PROHIBITED_INTERIOR_STYLE, @offset,
            "the geometric pattern interior style is prohibited by WebCGM 2.1"
          )
        end

        def read_real_precision(cursor, vdc)
          form = read_signed(cursor, @state.integer_bits,
                             "real precision form")
          first = read_signed(cursor, @state.integer_bits,
                              "real precision width")
          second = read_signed(cursor, @state.integer_bits,
                               "real precision width")
          return if form.nil? || first.nil? || second.nil?

          real_form = ClearText::Numbers.real_form_from_parts(form, first,
                                                              second)
          return if real_form.nil?

          if vdc
            @state.vdc_real_precision = real_form
          else
            @state.real_precision = real_form
          end
        end

        def precision_bits(value)
          [8, 16, 24, 32].include?(value) ? value : nil
        end

        def read_signed(cursor, bits, what)
          cursor.read_signed(bits, what)
        rescue ClearTextError
          nil
        end

        def read_real(cursor, precision, what)
          cursor.read_real(precision, what)
        rescue ClearTextError
          nil
        end

        def read_string(cursor, what)
          cursor.read_string(what)
        rescue ClearTextError
          nil
        end

        def read_vdc(cursor)
          if @state.vdc_type == :real
            read_real(cursor, @state.vdc_real_precision, "VDC")
          else
            value = read_signed(cursor, @state.vdc_integer_bits, "VDC")
            value&.to_f
          end
        end

        def read_extent(params)
          cursor = ClearText::Numbers::BinCursor.new(params, 0)
          extent = [[0.0, 0.0], [0.0, 0.0]]
          extent.each do |point|
            x_coord = read_vdc(cursor)
            return nil if x_coord.nil?

            y_coord = read_vdc(cursor)
            return nil if y_coord.nil?

            point[0] = x_coord
            point[1] = y_coord
          end
          extent
        end

        def zero_area?(extent)
          (extent[0][0] - extent[1][0]).abs < Float::EPSILON ||
            (extent[0][1] - extent[1][1]).abs < Float::EPSILON
        end

        def validate_required
          validate_metafile_delimiters
          validate_required_descriptors
          validate_required_picture
          validate_required_text_lists
        end

        def validate_metafile_delimiters
          unless @begin_metafile
            @report.error(
              DiagnosticCode::MISSING_BEGIN_METAFILE, @elements.first.offset,
              "the metafile has no BEGIN METAFILE element"
            )
          end
          return if @end_metafile

          @report.error(
            DiagnosticCode::MISSING_END_METAFILE, @elements.last.offset,
            "the metafile has no END METAFILE element"
          )
        end

        def validate_required_descriptors
          validate_missing(:version, DiagnosticCode::MISSING_METAFILE_VERSION,
                           "METAFILE VERSION is required by WebCGM 2.1")
          validate_missing(:description,
                           DiagnosticCode::MISSING_METAFILE_DESCRIPTION,
                           "METAFILE DESCRIPTION is required by WebCGM 2.1")
          validate_missing(:mflist,
                           DiagnosticCode::MISSING_METAFILE_ELEMENT_LIST,
                           "METAFILE ELEMENT LIST is required by WebCGM 2.1")
          validate_missing(
            :charcoding, DiagnosticCode::MISSING_CHARACTER_CODING_ANNOUNCER,
            "CHARACTER CODING ANNOUNCER is required by WebCGM 2.1"
          )
          validate_missing(:scaling, DiagnosticCode::MISSING_SCALING_MODE,
                           "SCALING MODE is required by WebCGM 2.1")
        end

        def validate_missing(key, code, message)
          return unless @seen[key].zero?

          @report.error(code, 0, message)
        end

        def validate_required_picture
          missing_picture_error(DiagnosticCode::MISSING_BEGIN_PICTURE,
                                @picture_count,
                                "WebCGM 2.1 requires exactly one picture")
          missing_picture_error(DiagnosticCode::MISSING_BEGIN_PICTURE_BODY,
                                @body_count,
                                "WebCGM 2.1 requires a BEGIN PICTURE BODY " \
                                "element")
          missing_picture_error(DiagnosticCode::MISSING_END_PICTURE,
                                @end_picture_count,
                                "WebCGM 2.1 requires an END PICTURE element")
        end

        def missing_picture_error(code, count, message)
          @report.error(code, 0, message) if count.zero?
        end

        def validate_required_text_lists
          return unless @has_text

          unless @seen_font_list
            @report.error(
              DiagnosticCode::MISSING_FONT_LIST, 0,
              "FONT LIST is required when the metafile contains graphical text"
            )
          end
          return if @seen_charset_list

          @report.error(
            DiagnosticCode::MISSING_CHARACTER_SET_LIST, 0,
            "CHARACTER SET LIST is required when the metafile contains " \
            "graphical text"
          )
        end
      end
    end
  end
end
