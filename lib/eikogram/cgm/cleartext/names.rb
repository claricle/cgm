# frozen_string_literal: true

module Eikogram
  module Cgm
    module ClearText
      # Clear-text element names and enumerated vocabularies for ISO/IEC
      # 8632-4. Names are compared case-insensitively with UNDERSCORE and
      # DOLLAR SIGN ignored (the standard's null characters).
      # rubocop:disable-next Metrics/ModuleLength
      module Names
        # A resolved clear-text element name. +incremental+ marks the
        # incremental point-list forms (INCRLINE, INCRMARKER and friends),
        # whose deltas accumulate into absolute points.
        Resolved = Data.define(:element_class, :identifier, :incremental)

        class << self
          # Resolve a normalized clear-text element name (upper-cased, with
          # underscores and dollar signs removed; this method normalizes any
          # input again).
          def lookup(name)
            LOOKUP[normalize_key(name)]
          end

          # The canonical clear-text element name used by the serializer, or
          # nil for an element outside the inventory.
          def canonical_name(element_class, identifier)
            CANONICAL[[element_class, identifier]]
          end

          # Map an enumerated value name to its numeric value for a
          # vocabulary, or nil when the name is not in the vocabulary.
          def vocabulary_value(vocabulary, name)
            table = VOCABULARY_VALUES[vocabulary]
            table && table[normalized(name)]
          end

          # The canonical clear-text name for an enumerated value, or nil.
          def vocabulary_name(vocabulary, value)
            table = VOCABULARY_NAMES[vocabulary]
            table && table[value]
          end

          def horizontal_alignment(name)
            HORIZONTAL_ALIGNMENTS[normalized(name)]
          end

          def horizontal_alignment_name(value)
            HORIZONTAL_ALIGNMENT_NAMES[value]
          end

          def vertical_alignment(name)
            VERTICAL_ALIGNMENTS[normalized(name)]
          end

          def vertical_alignment_name(value)
            VERTICAL_ALIGNMENT_NAMES[value]
          end

          def edge_flag(name)
            EDGE_FLAGS[normalized(name)]
          end

          def edge_flag_name(value)
            EDGE_FLAG_NAMES[value]
          end

          def close_type(name)
            CLOSE_TYPES[normalized(name)]
          end

          def close_type_name(value)
            CLOSE_TYPE_NAMES[value]
          end

          def charset_designator(name)
            CHARSET_DESIGNATORS[normalized(name)]
          end

          def charset_designator_name(value)
            CHARSET_DESIGNATOR_NAMES[value]
          end

          def viewport_mapping(name)
            VIEWPORT_MAPPINGS[normalized(name)]
          end

          def viewport_mapping_name(value)
            VIEWPORT_MAPPING_NAMES[value]
          end

          def viewport_alignment(name)
            VIEWPORT_ALIGNMENTS[normalized(name)]
          end

          def viewport_alignment_name(value)
            VIEWPORT_ALIGNMENT_NAMES[value]
          end

          def viewport_vertical_name(value)
            VIEWPORT_VERTICAL_NAMES[value]
          end

          # The vocabulary label that appears in an UnknownEnumValue message.
          def vocabulary_label(vocabulary)
            VOCABULARY_LABELS.fetch(vocabulary)
          end

          # Upper-case a clear-text name with the standard's null characters
          # and ASCII whitespace removed.
          def normalized(name)
            normalized = +""
            name.to_s.each_byte do |byte|
              next if byte == 95 || byte == 36 || ascii_space?(byte)

              normalized << (byte.between?(97, 122) ? byte - 32 : byte)
            end
            normalized
          end

          private

          def normalize_key(name)
            normalized(name)
          end

          def ascii_space?(byte)
            [32, 9, 10, 13, 11, 12, 8].include?(byte)
          end

          def build_lookup
            table = {}
            add = lambda do |names, klass, id, incremental = false|
              names.each do |name|
                table[name] = Resolved.new(
                  element_class: klass, identifier: id,
                  incremental: incremental
                )
              end
            end
            add_delimiters(add)
            add_metafile_descriptors(add)
            add_picture_descriptors(add)
            add_controls(add)
            add_primitives(add)
            add_attributes(add)
            add_externals(add)
            table
          end

          def add_delimiters(add)
            add.call(%w[NOOP], 0, 0)
            add.call(%w[BEGMF BEGMETAFILE BEGINMETAFILE], 0, 1)
            add.call(%w[ENDMF ENDMETAFILE], 0, 2)
            add.call(%w[BEGPIC BEGPICTURE BEGINPICTURE], 0, 3)
            add.call(%w[BEGPICBODY BEGPICTUREBODY BEGINPICTUREBODY], 0, 4)
            add.call(%w[ENDPIC ENDPICTURE], 0, 5)
            add.call(%w[BEGSEG BEGINSEGMENT], 0, 6)
            add.call(%w[ENDSEG ENDSEGMENT], 0, 7)
            add.call(%w[BEGFIG BEGINFIGURE], 0, 8)
            add.call(%w[ENDFIG ENDFIGURE], 0, 9)
            add.call(%w[BEGCOMPOLINE BEGINCOMPOUNDLINE], 0, 12)
            add.call(%w[ENDCOMPOLINE ENDCOMPOUNDLINE], 0, 13)
            add.call(%w[BEGCOMPOTEXTPATH BEGINCOMPOUNDTEXTPATH BEGCOMPTEXTPATH],
                     0, 14)
            add.call(%w[ENDCOMPOTEXTPATH ENDCOMPOUNDTEXTPATH ENDCOMPTEXTPATH],
                     0, 15)
            add.call(%w[BEGSYMBOLINSTANCE BEGSYMBOL BEGAPS], 0, 16)
            add.call(%w[ENDSYMBOLINSTANCE ENDSYMBOL ENDAPS], 0, 17)
          end

          def add_metafile_descriptors(add)
            add.call(%w[MFVERSION MFVERS METAFILEVERSION], 1, 1)
            add.call(%w[MFDESC METAFILEDESCRIPTION], 1, 2)
            add.call(%w[VDCTYPE], 1, 3)
            add.call(%w[INTEGERPREC INTEGERPRECISION], 1, 4)
            add.call(%w[REALPREC REALPRECISION], 1, 5)
            add.call(%w[INDEXPREC INDEXPRECISION], 1, 6)
            add.call(%w[COLRPREC COLOURPRECISION COLORPRECISION
                        COLRPRECISION], 1, 7)
            add.call(%w[COLRINDEXPREC COLOURINDEXPRECISION COLORINDEXPRECISION
                        COLRINDEXPRECISION], 1, 8)
            add.call(%w[MAXCOLRINDEX MAXIMUMCOLOURINDEX MAXCOLOURINDEX
                        MAXCOLORINDEX MAXIMUMCOLORINDEX], 1, 9)
            add.call(%w[COLRVALUEEXT COLOURVALUEEXTENT COLORVALUEEXTENT], 1, 10)
            add.call(%w[MFELEMLIST METAFILEELEMENTLIST], 1, 11)
            add.call(%w[BEGMFDEFAULTS METAFILEDEFAULTSREPLACEMENT
                        ENDMFDEFAULTS], 1, 12)
            add.call(%w[FONTLIST], 1, 13)
            add.call(%w[CHARSETLIST CHARACTERSETLIST], 1, 14)
            add.call(%w[CHARCODING CHARACTERCODINGANNOUNCER
                        CHARACTERCODING], 1, 15)
            add.call(%w[NAMEPREC NAMEPRECISION], 1, 16)
            add.call(%w[MAXVDCEXT MAXIMUMVDCEXTENT], 1, 17)
            add.call(%w[SEGPRIEXT SEGMENTPRIORITYEXTENT], 1, 18)
            add.call(%w[COLRMODEL COLOURMODEL COLORMODEL], 1, 19)
            add.call(%w[COLRCALIB COLOURCALIBRATION COLORCALIBRATION], 1, 20)
            add.call(%w[FONTPROP FONTPROPERTIES], 1, 21)
            add.call(%w[GLYPHMAP GLYPHMAPPING], 1, 22)
            add.call(%w[SYMBOLLIBLIST SYMBOLLIBRARYLIST SYMBOLLIST], 1, 23)
            add.call(%w[PICDIR PICTUREDIR PICTUREDIRECTORY], 1, 24)
          end

          def add_picture_descriptors(add)
            add.call(%w[SCALEMODE SCALINGMODE], 2, 1)
            add.call(%w[COLRMODE COLOURSELECTIONMODE COLORSELECTIONMODE], 2, 2)
            add.call(%w[LINEWIDTHMODE LINEWIDTHSPECIFICATIONMODE], 2, 3)
            add.call(%w[MARKERSIZEMODE MARKERSIZESPECIFICATIONMODE], 2, 4)
            add.call(%w[EDGEWIDTHMODE EDGEWIDTHSPECIFICATIONMODE], 2, 5)
            add.call(%w[VDCEXT VDCEXTENT], 2, 6)
            add.call(%w[BACKCOLR BACKGROUNDCOLOUR BACKGROUNDCOLOR], 2, 7)
            add.call(%w[DEVVP DEVICEVIEWPORT DEVVIEWPORT], 2, 8)
            add.call(%w[DEVVPMODE DEVICEVIEWPORTSPECIFICATIONMODE], 2, 9)
            add.call(%w[DEVVPMAP DEVICEVIEWPORTMAPPING], 2, 10)
            add.call(%w[LINEREP LINEREPRESENTATION], 2, 11)
            add.call(%w[MARKERREP MARKERREPRESENTATION], 2, 12)
            add.call(%w[TEXTREP TEXTREPRESENTATION], 2, 13)
            add.call(%w[FILLREP FILLREPRESENTATION], 2, 14)
            add.call(%w[EDGEREP EDGEREPRESENTATION], 2, 15)
            add.call(%w[INTSTYLEHATCH INTERIORSTYLEFORHATCHING
                        HATCHSTYLEDEF], 2, 16)
            add.call(%w[INTSTYLEGEOPAT INTERIORSTYLEFORGEOMETRICPATTERN
                        GEOPATDEF], 2, 17)
            add.call(%w[PATTABLE PATTERNTABLE], 2, 18)
          end

          def add_controls(add)
            add.call(%w[VDCINTEGERPREC VDCINTEGERPRECISION], 3, 1)
            add.call(%w[VDCREALPREC VDCREALPRECISION], 3, 2)
            add.call(%w[AUXCOLR AUXILIARYCOLOUR AUXILIARYCOLOR], 3, 3)
            add.call(%w[TRANSPARENCY], 3, 4)
            add.call(%w[CLIPRECT CLIPRECTANGLE], 3, 5)
            add.call(%w[CLIP CLIPINDICATOR], 3, 6)
            add.call(%w[LINECLIPMODE LINECLIPPINGMODE], 3, 7)
            add.call(%w[MARKERCLIPMODE MARKERCLIPPINGMODE], 3, 8)
            add.call(%w[EDGECLIPMODE EDGECLIPPINGMODE], 3, 9)
            add.call(%w[NEWREGION], 3, 10)
            add.call(%w[SAVEPRIMCONT SAVEPRIMITIVECONTEXT], 3, 11)
            add.call(%w[RESPRIMCONT RESTOREPRIMITIVECONTEXT], 3, 12)
          end

          def add_primitives(add)
            add.call(%w[LINE POLYLINE], 4, 1)
            add.call(%w[INCRLINE INCRPOLYLINE], 4, 1, true)
            add.call(%w[DISJTLINE DISJOINTPOLYLINE], 4, 2)
            add.call(%w[INCRDISJTLINE INCRDISJOINTPOLYLINE], 4, 2, true)
            add.call(%w[MARKER POLYMARKER], 4, 3)
            add.call(%w[INCRMARKER INCRPOLYMARKER], 4, 3, true)
            add.call(%w[TEXT], 4, 4)
            add.call(%w[RESTRTEXT RESTRICTEDTEXT], 4, 5)
            add.call(%w[APNDTEXT APPENDTEXT], 4, 6)
            add.call(%w[POLYGON], 4, 7)
            add.call(%w[INCRPOLYGON], 4, 7, true)
            add.call(%w[POLYGONSET], 4, 8)
            add.call(%w[INCRPOLYGONSET], 4, 8, true)
            add.call(%w[CELLARRAY], 4, 9)
            add.call(%w[GDP GENERALIZEDDRAWINGPRIMITIVE], 4, 10)
            add.call(%w[RECT RECTANGLE], 4, 11)
            add.call(%w[CIRCLE], 4, 12)
            add.call(%w[ARC3PT CIRCULARARC3POINT], 4, 13)
            add.call(%w[ARC3PTCLOSE CIRCULARARC3POINTCLOSE], 4, 14)
            add.call(%w[ARCCTR CIRCULARARCCENTRE CIRCULARARCCENTER], 4, 15)
            add.call(%w[ARCCTRCLOSE CIRCULARARCCENTRECLOSE
                        CIRCULARARCCENTERCLOSE], 4, 16)
            add.call(%w[ELLIPSE], 4, 17)
            add.call(%w[ELLIPARC ELLIPTICALARC], 4, 18)
            add.call(%w[ELLIPARCCLOSE ELLIPTICALARCCLOSE], 4, 19)
          end

          def add_attributes(add)
            add.call(%w[LINEINDEX LINEBUNDLEINDEX], 5, 1)
            add.call(%w[LINETYPE], 5, 2)
            add.call(%w[LINEWIDTH], 5, 3)
            add.call(%w[LINECOLR LINECOLOUR LINECOLOR], 5, 4)
            add.call(%w[MARKERINDEX MARKERBUNDLEINDEX], 5, 5)
            add.call(%w[MARKERTYPE], 5, 6)
            add.call(%w[MARKERSIZE], 5, 7)
            add.call(%w[MARKERCOLR MARKERCOLOUR MARKERCOLOR], 5, 8)
            add.call(%w[TEXTINDEX TEXTBUNDLEINDEX], 5, 9)
            add.call(%w[TEXTFONTINDEX], 5, 10)
            add.call(%w[TEXTPREC TEXTPRECISION], 5, 11)
            add.call(%w[CHAREXPAN CHARACTEREXPANSIONFACTOR], 5, 12)
            add.call(%w[CHARSPACE CHARACTERSPACING], 5, 13)
            add.call(%w[TEXTCOLR TEXTCOLOUR TEXTCOLOR], 5, 14)
            add.call(%w[CHARHEIGHT CHARACTERHEIGHT], 5, 15)
            add.call(%w[CHARORI CHARACTERORIENTATION], 5, 16)
            add.call(%w[TEXTPATH], 5, 17)
            add.call(%w[TEXTALIGN TEXTALIGNMENT], 5, 18)
            add.call(%w[CHARSETINDEX CHARACTERSETINDEX], 5, 19)
            add.call(%w[ALTCHARSETINDEX ALTERNATECHARACTERSETINDEX], 5, 20)
            add.call(%w[FILLINDEX FILLBUNDLEINDEX], 5, 21)
            add.call(%w[INTSTYLE INTERIORSTYLE], 5, 22)
            add.call(%w[FILLCOLR FILLCOLOUR FILLCOLOR], 5, 23)
            add.call(%w[HATCHINDEX], 5, 24)
            add.call(%w[PATINDEX PATTERNINDEX], 5, 25)
            add.call(%w[EDGEINDEX EDGEBUNDLEINDEX], 5, 26)
            add.call(%w[EDGETYPE], 5, 27)
            add.call(%w[EDGEWIDTH], 5, 28)
            add.call(%w[EDGECOLR EDGECOLOUR EDGECOLOR], 5, 29)
            add.call(%w[EDGEVIS EDGEVISIBILITY], 5, 30)
          end

          def add_externals(add)
            add.call(%w[ESCAPE], 6, 1)
            add.call(%w[MESSAGE], 7, 1)
            add.call(%w[APPLDATA APPLICATIONDATA], 7, 2)
          end

          def build_canonical
            {
              [0, 0] => "NOOP", [0, 1] => "BEGMF", [0, 2] => "ENDMF",
              [0, 3] => "BEGPIC", [0, 4] => "BEGPICBODY", [0, 5] => "ENDPIC",
              [0, 6] => "BEGSEG", [0, 7] => "ENDSEG", [0, 8] => "BEGFIG",
              [0, 9] => "ENDFIG", [0, 12] => "BEGCOMPOLINE",
              [0, 13] => "ENDCOMPOLINE", [0, 14] => "BEGCOMPOTEXTPATH",
              [0, 15] => "ENDCOMPOTEXTPATH", [0, 16] => "BEGSYMBOLINSTANCE",
              [0, 17] => "ENDSYMBOLINSTANCE",
              [1, 1] => "MFVERSION", [1, 2] => "MFDESC", [1, 3] => "VDCTYPE",
              [1, 4] => "INTEGERPREC", [1, 5] => "REALPREC",
              [1, 6] => "INDEXPREC", [1, 7] => "COLRPREC",
              [1, 8] => "COLRINDEXPREC", [1, 9] => "MAXCOLRINDEX",
              [1, 10] => "COLRVALUEEXT", [1, 11] => "MFELEMLIST",
              [1, 12] => "BEGMFDEFAULTS", [1, 13] => "FONTLIST",
              [1, 14] => "CHARSETLIST", [1, 15] => "CHARCODING",
              [1, 16] => "NAMEPREC", [1, 17] => "MAXVDCEXT",
              [1, 18] => "SEGPRIEXT", [1, 19] => "COLRMODEL",
              [1, 20] => "COLRCALIB", [1, 21] => "FONTPROP",
              [1, 22] => "GLYPHMAP", [1, 23] => "SYMBOLLIBLIST",
              [1, 24] => "PICDIR",
              [2, 1] => "SCALEMODE", [2, 2] => "COLRMODE",
              [2, 3] => "LINEWIDTHMODE", [2, 4] => "MARKERSIZEMODE",
              [2, 5] => "EDGEWIDTHMODE", [2, 6] => "VDCEXT",
              [2, 7] => "BACKCOLR", [2, 8] => "DEVVP", [2, 9] => "DEVVPMODE",
              [2, 10] => "DEVVPMAP", [2, 11] => "LINEREP",
              [2, 12] => "MARKERREP", [2, 13] => "TEXTREP",
              [2, 14] => "FILLREP", [2, 15] => "EDGEREP",
              [2, 16] => "INTSTYLEHATCH", [2, 17] => "INTSTYLEGEOPAT",
              [2, 18] => "PATTABLE",
              [3, 1] => "VDCINTEGERPREC", [3, 2] => "VDCREALPREC",
              [3, 3] => "AUXCOLR", [3, 4] => "TRANSPARENCY",
              [3, 5] => "CLIPRECT", [3, 6] => "CLIP",
              [3, 7] => "LINECLIPMODE", [3, 8] => "MARKERCLIPMODE",
              [3, 9] => "EDGECLIPMODE", [3, 10] => "NEWREGION",
              [3, 11] => "SAVEPRIMCONT", [3, 12] => "RESPRIMCONT",
              [4, 1] => "LINE", [4, 2] => "DISJTLINE", [4, 3] => "MARKER",
              [4, 4] => "TEXT", [4, 5] => "RESTRTEXT", [4, 6] => "APNDTEXT",
              [4, 7] => "POLYGON", [4, 8] => "POLYGONSET",
              [4, 9] => "CELLARRAY", [4, 10] => "GDP", [4, 11] => "RECT",
              [4, 12] => "CIRCLE", [4, 13] => "ARC3PT",
              [4, 14] => "ARC3PTCLOSE", [4, 15] => "ARCCTR",
              [4, 16] => "ARCCTRCLOSE", [4, 17] => "ELLIPSE",
              [4, 18] => "ELLIPARC", [4, 19] => "ELLIPARCCLOSE",
              [5, 1] => "LINEINDEX", [5, 2] => "LINETYPE",
              [5, 3] => "LINEWIDTH", [5, 4] => "LINECOLR",
              [5, 5] => "MARKERINDEX", [5, 6] => "MARKERTYPE",
              [5, 7] => "MARKERSIZE", [5, 8] => "MARKERCOLR",
              [5, 9] => "TEXTINDEX", [5, 10] => "TEXTFONTINDEX",
              [5, 11] => "TEXTPREC", [5, 12] => "CHAREXPAN",
              [5, 13] => "CHARSPACE", [5, 14] => "TEXTCOLR",
              [5, 15] => "CHARHEIGHT", [5, 16] => "CHARORI",
              [5, 17] => "TEXTPATH", [5, 18] => "TEXTALIGN",
              [5, 19] => "CHARSETINDEX", [5, 20] => "ALTCHARSETINDEX",
              [5, 21] => "FILLINDEX", [5, 22] => "INTSTYLE",
              [5, 23] => "FILLCOLR", [5, 24] => "HATCHINDEX",
              [5, 25] => "PATINDEX", [5, 26] => "EDGEINDEX",
              [5, 27] => "EDGETYPE", [5, 28] => "EDGEWIDTH",
              [5, 29] => "EDGECOLR", [5, 30] => "EDGEVIS",
              [6, 1] => "ESCAPE", [7, 1] => "MESSAGE", [7, 2] => "APPLDATA"
            }.freeze
          end
        end

        # GLOBAL READ-ONLY: the name tables are built once here, deep-frozen
        # with Ractor.make_shareable and shared with every Ractor.
        LOOKUP = Ractor.make_shareable(build_lookup)
        CANONICAL = Ractor.make_shareable(build_canonical)

        VOCABULARY_LABELS = {
          coding_announcers: "character coding announcer",
          colour_selection_modes: "colour selection mode",
          interior_styles: "interior style",
          on_off: "on/off",
          scaling_modes: "scaling mode",
          specification_modes: "specification mode",
          text_paths: "text path",
          text_precisions: "text precision",
          vdc_types: "VDC type",
        }.freeze

        VOCABULARY_VALUES = {
          coding_announcers: {
            "BASIC7BIT" => 0, "BASIC8BIT" => 1, "EXTD7BIT" => 2,
            "EXTENDED7BIT" => 2, "EXTD8BIT" => 3, "EXTENDED8BIT" => 3
          }.freeze,
          colour_selection_modes: { "INDEXED" => 0, "DIRECT" => 1 }.freeze,
          interior_styles: {
            "HOLLOW" => 0, "SOLID" => 1, "PAT" => 2, "PATTERN" => 2,
            "HATCH" => 3, "EMPTY" => 4, "GEOMETRIC" => 5, "GEOPAT" => 5,
            "GEOMETRICPATTERN" => 5, "INTERPOLATED" => 6, "INTERP" => 6
          }.freeze,
          on_off: { "OFF" => 0, "ON" => 1 }.freeze,
          scaling_modes: { "ABSTRACT" => 0, "METRIC" => 1 }.freeze,
          specification_modes: {
            "ABSOLUTE" => 0, "ABS" => 0, "SCALED" => 1, "FRACTIONAL" => 2,
            "FRACTION" => 2, "MILLIMETRE" => 3, "MILLIMETER" => 3,
            "METRIC" => 3
          }.freeze,
          text_paths: {
            "RIGHT" => 0, "LEFT" => 1, "UP" => 2, "DOWN" => 3
          }.freeze,
          text_precisions: {
            "STRING" => 0, "CHAR" => 1, "CHARACTER" => 1, "STROKE" => 2
          }.freeze,
          vdc_types: { "INTEGER" => 0, "REAL" => 1 }.freeze,
        }.freeze

        VOCABULARY_NAMES = {
          coding_announcers: {
            0 => "BASIC7BIT", 1 => "BASIC8BIT", 2 => "EXTD7BIT",
            3 => "EXTD8BIT"
          }.freeze,
          colour_selection_modes: { 0 => "INDEXED", 1 => "DIRECT" }.freeze,
          interior_styles: {
            0 => "HOLLOW", 1 => "SOLID", 2 => "PATTERN", 3 => "HATCH",
            4 => "EMPTY", 5 => "GEOMETRIC", 6 => "INTERPOLATED"
          }.freeze,
          on_off: { 0 => "OFF", 1 => "ON" }.freeze,
          scaling_modes: { 0 => "ABSTRACT", 1 => "METRIC" }.freeze,
          specification_modes: {
            0 => "ABSOLUTE", 1 => "SCALED", 2 => "FRACTIONAL",
            3 => "MILLIMETRE"
          }.freeze,
          text_paths: {
            0 => "RIGHT", 1 => "LEFT", 2 => "UP", 3 => "DOWN"
          }.freeze,
          text_precisions: {
            0 => "STRING", 1 => "CHAR", 2 => "STROKE"
          }.freeze,
          vdc_types: { 0 => "INTEGER", 1 => "REAL" }.freeze,
        }.freeze

        HORIZONTAL_ALIGNMENTS = {
          "NORMHORIZ" => 0, "NORMAL" => 0, "LEFT" => 1, "CTR" => 2,
          "CENTRE" => 2, "CENTER" => 2, "RIGHT" => 3, "CONTHORIZ" => 4,
          "CONTINUOUS" => 4
        }.freeze
        HORIZONTAL_ALIGNMENT_NAMES = {
          0 => "NORMHORIZ", 1 => "LEFT", 2 => "CTR", 3 => "RIGHT",
          4 => "CONTHORIZ"
        }.freeze

        VERTICAL_ALIGNMENTS = {
          "NORMVERT" => 0, "NORMAL" => 0, "TOP" => 1, "CAP" => 2,
          "HALF" => 3, "BASE" => 4, "BOTTOM" => 5, "CONTVERT" => 6,
          "CONTINUOUS" => 6
        }.freeze
        VERTICAL_ALIGNMENT_NAMES = {
          0 => "NORMVERT", 1 => "TOP", 2 => "CAP", 3 => "HALF", 4 => "BASE",
          5 => "BOTTOM", 6 => "CONTVERT"
        }.freeze

        EDGE_FLAGS = {
          "INVIS" => 0, "INVISIBLE" => 0, "VIS" => 1, "VISIBLE" => 1,
          "CLOSEINVIS" => 2, "CLOSEINVISIBLE" => 2, "CLOSEVIS" => 3,
          "CLOSEVISIBLE" => 3
        }.freeze
        EDGE_FLAG_NAMES = {
          0 => "INVIS", 1 => "VIS", 2 => "CLOSEINVIS", 3 => "CLOSEVIS"
        }.freeze

        CLOSE_TYPES = { "PIE" => 0, "CHORD" => 1 }.freeze
        CLOSE_TYPE_NAMES = { 0 => "PIE", 1 => "CHORD" }.freeze

        CHARSET_DESIGNATORS = {
          "STD94" => 1, "ISO646" => 1, "STD96" => 2, "STD94MULTIBYTE" => 3,
          "STD96MULTIBYTE" => 4, "COMPLETECODE" => 5
        }.freeze
        CHARSET_DESIGNATOR_NAMES = {
          1 => "STD94", 2 => "STD96", 3 => "STD94MULTIBYTE",
          4 => "STD96MULTIBYTE", 5 => "COMPLETECODE"
        }.freeze

        VIEWPORT_MAPPINGS = { "NOTFORCED" => 0, "FORCED" => 1 }.freeze
        VIEWPORT_MAPPING_NAMES = { 0 => "NOTFORCED", 1 => "FORCED" }.freeze

        VIEWPORT_ALIGNMENTS = {
          "LEFT" => 0, "BOTTOM" => 0, "MIN" => 0, "CENTRE" => 1,
          "CENTER" => 1, "CTR" => 1, "RIGHT" => 2, "TOP" => 2, "MAX" => 2
        }.freeze
        VIEWPORT_ALIGNMENT_NAMES = {
          0 => "LEFT", 1 => "CENTRE", 2 => "RIGHT"
        }.freeze
        VIEWPORT_VERTICAL_NAMES = {
          0 => "BOTTOM", 1 => "CENTRE", 2 => "TOP"
        }.freeze
      end
    end
  end
end
