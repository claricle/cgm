# frozen_string_literal: true

require "spec_helper"

RSpec.describe Eikogram::Cgm::Catalogue do
  let(:entries) { described_class::Inventory::ENTRIES }
  let(:specs) { described_class.specs }

  it "keys every element by a unique class and identifier" do
    expect(specs.size).to eq(entries.size)
  end

  it "names every element in the upper-case form of the standard" do
    expect(entries.map do |entry|
      entry[:name]
    end).to all(match(/\A[A-Z0-9][A-Z0-9 -]*\z/))
  end

  it "declares a decoder for every element kind" do
    specs.each_value do |spec|
      expect(Eikogram::Cgm::Binary::Decoder::DECODERS).to include(spec.kind)
    end
  end

  it "declares a vocabulary for every enumerated element" do
    enumerated_kinds = %i[enum vdc_type coding_announcer]
    specs.each_value do |spec|
      next unless enumerated_kinds.include?(spec.kind)

      expect(spec.vocabulary_table).to be_a(Hash)
    end
  end

  it "names the element classes" do
    expect(described_class.class_name(0)).to eq("Delimiter")
    expect(described_class.class_name(1)).to eq("Metafile descriptor")
    expect(described_class.class_name(4)).to eq("Graphical primitive")
    expect(described_class.class_name(5)).to eq("Attribute")
  end

  it "resolves the delimiter elements" do
    expect(described_class.name(0, 1)).to eq("BEGIN METAFILE")
    expect(described_class.name(0, 2)).to eq("END METAFILE")
    expect(described_class.name(0, 3)).to eq("BEGIN PICTURE")
    expect(described_class.name(0, 4)).to eq("BEGIN PICTURE BODY")
    expect(described_class.name(0, 5)).to eq("END PICTURE")
  end

  describe "ISO/IEC 8632 metafile descriptors" do
    {
      8 => ["COLOUR INDEX PRECISION", "COLRINDEXPREC"],
      9 => ["MAXIMUM COLOUR INDEX", "MAXCOLRINDEX"],
      10 => ["COLOUR VALUE EXTENT", "COLRVALUEEXT"],
      11 => ["METAFILE ELEMENT LIST", "MFELEMLIST"],
      12 => ["METAFILE DEFAULTS REPLACEMENT", "BEGMFDEFAULTS"],
      13 => ["FONT LIST", "FONTLIST"],
      14 => ["CHARACTER SET LIST", "CHARSETLIST"],
      15 => ["CHARACTER CODING ANNOUNCER", "CHARCODING"],
      16 => ["NAME PRECISION", "NAMEPREC"],
      17 => ["MAXIMUM VDC EXTENT", "MAXVDCEXT"],
      18 => ["SEGMENT PRIORITY EXTENT", "SEGPRIEXT"],
      19 => ["COLOUR MODEL", "COLRMODEL"],
      20 => ["COLOUR CALIBRATION", "COLRCALIB"],
      21 => ["FONT PROPERTIES", "FONTPROP"],
      22 => ["GLYPH MAPPING", "GLYPHMAP"],
      23 => ["SYMBOL LIBRARY LIST", "SYMBOLLIBLIST"],
      24 => ["PICTURE DIRECTORY", "PICDIR"],
    }.each do |id, (name, keyword)|
      it "maps #{name} to class 1, identifier #{id} in both encodings" do
        names = Eikogram::Cgm::ClearText::Names
        expect(described_class.name(1, id)).to eq(name)
        expect(names.canonical_name(1, id)).to eq(keyword)
        expect(names.lookup(keyword))
          .to have_attributes(element_class: 1, identifier: id)
        expect(names.lookup(name)).to eq(names.lookup(keyword))
      end
    end

    it "resolves both defaults delimiters to the replacement descriptor" do
      names = Eikogram::Cgm::ClearText::Names
      expect(names.lookup("ENDMFDEFAULTS")).to eq(names.lookup("BEGMFDEFAULTS"))
    end
  end

  it "falls back to a generic name for an element outside the inventory" do
    expect(described_class.name(15, 99)).to eq("CLASS 15 ELEMENT 99")
  end
end
