# frozen_string_literal: true

module Eikogram
  module Cgm
    module Catalogue
      # The element inventory of ISO/IEC 8632-1, restated as data. Each entry
      # names one element, fixes how its parameter list is decoded, and names
      # the state transition that the element carries out after its parameters
      # have been decoded. An entry without a kind keeps the parameter octets
      # undecoded.
      #
      # This file is a data table, so the line count follows the standard and
      # not a design choice.
      # rubocop:disable Metrics/ModuleLength
      module Inventory
        DELIMITERS = [
          { class: 0, id: 0, name: "NO-OP", kind: :raw },
          { class: 0, id: 1, name: "BEGIN METAFILE", kind: :string },
          { class: 0, id: 2, name: "END METAFILE", kind: :empty },
          { class: 0, id: 3, name: "BEGIN PICTURE", kind: :string,
            apply: :reset_picture },
          { class: 0, id: 4, name: "BEGIN PICTURE BODY", kind: :empty },
          { class: 0, id: 5, name: "END PICTURE", kind: :empty },
          { class: 0, id: 6, name: "BEGIN SEGMENT", kind: :raw },
          { class: 0, id: 7, name: "END SEGMENT", kind: :empty },
          { class: 0, id: 8, name: "BEGIN FIGURE", kind: :raw },
          { class: 0, id: 9, name: "END FIGURE", kind: :empty },
          { class: 0, id: 12, name: "BEGIN COMPOUND LINE", kind: :empty },
          { class: 0, id: 13, name: "END COMPOUND LINE", kind: :empty },
          { class: 0, id: 14, name: "BEGIN COMPOUND TEXT PATH", kind: :empty },
          { class: 0, id: 15, name: "END COMPOUND TEXT PATH", kind: :empty },
          { class: 0, id: 16, name: "BEGIN SYMBOL INSTANCE", kind: :raw },
          { class: 0, id: 17, name: "END SYMBOL INSTANCE", kind: :empty },
        ].freeze

        METAFILE_DESCRIPTORS = [
          { class: 1, id: 1, name: "METAFILE VERSION", kind: :version },
          { class: 1, id: 2, name: "METAFILE DESCRIPTION", kind: :string },
          { class: 1, id: 3, name: "VDC TYPE", kind: :vdc_type,
            vocabulary: :vdc_types, apply: :vdc_type },
          { class: 1, id: 4, name: "INTEGER PRECISION", kind: :precision,
            apply: :integer_precision },
          { class: 1, id: 5, name: "REAL PRECISION", kind: :real_precision,
            apply: :real_precision },
          { class: 1, id: 6, name: "INDEX PRECISION", kind: :precision,
            apply: :index_precision },
          { class: 1, id: 7, name: "COLOUR PRECISION", kind: :precision,
            apply: :colour_precision },
          { class: 1, id: 8, name: "COLOUR INDEX PRECISION", kind: :precision,
            apply: :colour_index_precision },
          { class: 1, id: 9, name: "MAXIMUM COLOUR INDEX",
            kind: :colour_index },
          { class: 1, id: 10, name: "COLOUR VALUE EXTENT", kind: :raw },
          { class: 1, id: 11, name: "METAFILE ELEMENT LIST", kind: :raw },
          { class: 1, id: 12, name: "METAFILE DEFAULTS REPLACEMENT",
            kind: :raw },
          { class: 1, id: 13, name: "FONT LIST", kind: :font_list },
          { class: 1, id: 14, name: "CHARACTER SET LIST", kind: :raw },
          { class: 1, id: 15, name: "CHARACTER CODING ANNOUNCER",
            kind: :coding_announcer, vocabulary: :coding_announcers },
          { class: 1, id: 16, name: "NAME PRECISION", kind: :precision,
            apply: :name_precision },
          { class: 1, id: 17, name: "MAXIMUM VDC EXTENT", kind: :extent },
          { class: 1, id: 18, name: "SEGMENT PRIORITY EXTENT", kind: :raw },
          { class: 1, id: 19, name: "COLOUR MODEL", kind: :index },
          { class: 1, id: 20, name: "COLOUR CALIBRATION", kind: :raw },
          { class: 1, id: 21, name: "FONT PROPERTIES", kind: :raw },
          { class: 1, id: 22, name: "GLYPH MAPPING", kind: :raw },
          { class: 1, id: 23, name: "SYMBOL LIBRARY LIST", kind: :raw },
          { class: 1, id: 24, name: "PICTURE DIRECTORY", kind: :raw },
        ].freeze

        PICTURE_DESCRIPTORS = [
          { class: 2, id: 1, name: "SCALING MODE", kind: :scaling_mode,
            vocabulary: :scaling_modes },
          { class: 2, id: 2, name: "COLOUR SELECTION MODE", kind: :enum,
            vocabulary: :colour_selection_modes,
            apply: :colour_selection_mode },
          { class: 2, id: 3, name: "LINE WIDTH SPECIFICATION MODE", kind: :enum,
            vocabulary: :specification_modes, apply: :line_width_spec_mode },
          { class: 2, id: 4, name: "MARKER SIZE SPECIFICATION MODE",
            kind: :enum, vocabulary: :specification_modes,
            apply: :marker_size_spec_mode },
          { class: 2, id: 5, name: "EDGE WIDTH SPECIFICATION MODE", kind: :enum,
            vocabulary: :specification_modes, apply: :edge_width_spec_mode },
          { class: 2, id: 6, name: "VDC EXTENT", kind: :extent },
          { class: 2, id: 7, name: "BACKGROUND COLOUR", kind: :colour },
          { class: 2, id: 8, name: "DEVICE VIEWPORT", kind: :raw },
          { class: 2, id: 9, name: "DEVICE VIEWPORT SPECIFICATION MODE",
            kind: :enum, vocabulary: :specification_modes },
          { class: 2, id: 10, name: "DEVICE VIEWPORT MAPPING", kind: :raw },
          { class: 2, id: 11, name: "LINE REPRESENTATION", kind: :raw },
          { class: 2, id: 12, name: "MARKER REPRESENTATION", kind: :raw },
          { class: 2, id: 13, name: "TEXT REPRESENTATION", kind: :raw },
          { class: 2, id: 14, name: "FILL REPRESENTATION", kind: :raw },
          { class: 2, id: 15, name: "EDGE REPRESENTATION", kind: :raw },
          { class: 2, id: 16, name: "INTERIOR STYLE FOR HATCHING", kind: :raw },
          { class: 2, id: 17, name: "INTERIOR STYLE FOR GEOMETRIC PATTERN",
            kind: :raw },
          { class: 2, id: 18, name: "PATTERN TABLE", kind: :raw },
        ].freeze

        CONTROLS = [
          { class: 3, id: 1, name: "VDC INTEGER PRECISION", kind: :precision,
            apply: :vdc_integer_precision },
          { class: 3, id: 2, name: "VDC REAL PRECISION", kind: :real_precision,
            apply: :vdc_real_precision },
          { class: 3, id: 3, name: "AUXILIARY COLOUR", kind: :colour },
          { class: 3, id: 4, name: "TRANSPARENCY", kind: :enum,
            vocabulary: :on_off },
          { class: 3, id: 5, name: "CLIP RECTANGLE", kind: :extent },
          { class: 3, id: 6, name: "CLIP INDICATOR", kind: :enum,
            vocabulary: :on_off },
          { class: 3, id: 7, name: "LINE CLIPPING MODE", kind: :enum,
            vocabulary: :on_off },
          { class: 3, id: 8, name: "MARKER CLIPPING MODE", kind: :enum,
            vocabulary: :on_off },
          { class: 3, id: 9, name: "EDGE CLIPPING MODE", kind: :enum,
            vocabulary: :on_off },
          { class: 3, id: 10, name: "NEW REGION", kind: :extent },
          { class: 3, id: 11, name: "SAVE PRIMITIVE CONTEXT", kind: :empty },
          { class: 3, id: 12, name: "RESTORE PRIMITIVE CONTEXT", kind: :empty },
        ].freeze

        PRIMITIVES = [
          { class: 4, id: 1, name: "POLYLINE", kind: :point_list },
          { class: 4, id: 2, name: "DISJOINT POLYLINE", kind: :raw },
          { class: 4, id: 3, name: "POLYMARKER", kind: :point_list },
          { class: 4, id: 4, name: "TEXT", kind: :text },
          { class: 4, id: 5, name: "RESTRICTED TEXT", kind: :restricted_text },
          { class: 4, id: 6, name: "APPEND TEXT", kind: :text },
          { class: 4, id: 7, name: "POLYGON", kind: :point_list },
          { class: 4, id: 8, name: "POLYGON SET", kind: :raw },
          { class: 4, id: 9, name: "CELL ARRAY", kind: :raw },
          { class: 4, id: 10, name: "GENERALIZED DRAWING PRIMITIVE",
            kind: :raw },
          { class: 4, id: 11, name: "RECTANGLE", kind: :extent },
          { class: 4, id: 12, name: "CIRCLE", kind: :circle },
          { class: 4, id: 13, name: "CIRCULAR ARC 3 POINT", kind: :raw },
          { class: 4, id: 14, name: "CIRCULAR ARC 3 POINT CLOSE", kind: :raw },
          { class: 4, id: 15, name: "CIRCULAR ARC CENTRE", kind: :raw },
          { class: 4, id: 16, name: "CIRCULAR ARC CENTRE CLOSE", kind: :raw },
          { class: 4, id: 17, name: "ELLIPSE", kind: :ellipse },
          { class: 4, id: 18, name: "ELLIPTICAL ARC", kind: :raw },
          { class: 4, id: 19, name: "ELLIPTICAL ARC CLOSE", kind: :raw },
        ].freeze

        ATTRIBUTES = [
          { class: 5, id: 1, name: "LINE BUNDLE INDEX", kind: :index },
          { class: 5, id: 2, name: "LINE TYPE", kind: :index },
          { class: 5, id: 3, name: "LINE WIDTH", kind: :line_size },
          { class: 5, id: 4, name: "LINE COLOUR", kind: :colour },
          { class: 5, id: 5, name: "MARKER BUNDLE INDEX", kind: :index },
          { class: 5, id: 6, name: "MARKER TYPE", kind: :index },
          { class: 5, id: 7, name: "MARKER SIZE", kind: :marker_size },
          { class: 5, id: 8, name: "MARKER COLOUR", kind: :colour },
          { class: 5, id: 9, name: "TEXT BUNDLE INDEX", kind: :index },
          { class: 5, id: 10, name: "TEXT FONT INDEX", kind: :index },
          { class: 5, id: 11, name: "TEXT PRECISION", kind: :enum,
            vocabulary: :text_precisions },
          { class: 5, id: 12, name: "CHARACTER EXPANSION FACTOR", kind: :real },
          { class: 5, id: 13, name: "CHARACTER SPACING", kind: :real },
          { class: 5, id: 14, name: "TEXT COLOUR", kind: :colour },
          { class: 5, id: 15, name: "CHARACTER HEIGHT", kind: :vdc },
          { class: 5, id: 16, name: "CHARACTER ORIENTATION", kind: :raw },
          { class: 5, id: 17, name: "TEXT PATH", kind: :enum,
            vocabulary: :text_paths },
          { class: 5, id: 18, name: "TEXT ALIGNMENT", kind: :raw },
          { class: 5, id: 19, name: "CHARACTER SET INDEX", kind: :index },
          { class: 5, id: 20, name: "ALTERNATE CHARACTER SET INDEX",
            kind: :index },
          { class: 5, id: 21, name: "FILL BUNDLE INDEX", kind: :index },
          { class: 5, id: 22, name: "INTERIOR STYLE", kind: :enum,
            vocabulary: :interior_styles },
          { class: 5, id: 23, name: "FILL COLOUR", kind: :colour },
          { class: 5, id: 24, name: "HATCH INDEX", kind: :index },
          { class: 5, id: 25, name: "PATTERN INDEX", kind: :index },
          { class: 5, id: 26, name: "EDGE BUNDLE INDEX", kind: :index },
          { class: 5, id: 27, name: "EDGE TYPE", kind: :index },
          { class: 5, id: 28, name: "EDGE WIDTH", kind: :edge_size },
          { class: 5, id: 29, name: "EDGE COLOUR", kind: :colour },
          { class: 5, id: 30, name: "EDGE VISIBILITY", kind: :enum,
            vocabulary: :on_off },
        ].freeze

        EXTERNALS = [
          { class: 6, id: 1, name: "ESCAPE", kind: :raw },
          { class: 7, id: 1, name: "MESSAGE", kind: :raw },
          { class: 7, id: 2, name: "APPLICATION DATA", kind: :raw },
        ].freeze

        ENTRIES = (DELIMITERS + METAFILE_DESCRIPTORS + PICTURE_DESCRIPTORS +
                   CONTROLS + PRIMITIVES + ATTRIBUTES + EXTERNALS).freeze

        # GLOBAL READ-ONLY: every table of the inventory is deep-frozen once
        # here — Ractor.make_shareable freezes in place — so that a worker
        # Ractor reads the same shareable element data as the main Ractor.
        [DELIMITERS, METAFILE_DESCRIPTORS, PICTURE_DESCRIPTORS, CONTROLS,
         PRIMITIVES, ATTRIBUTES, EXTERNALS, ENTRIES].each do |table|
          Ractor.make_shareable(table)
        end
      end
    end
  end
  # rubocop:enable Metrics/ModuleLength
end
