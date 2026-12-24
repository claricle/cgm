# frozen_string_literal: true

require "spec_helper"

RSpec.describe Eikogram::Cgm::Binary::Parser do
  let(:document) { Eikogram::Cgm.parse(CgmFixtures.minimal) }
  let(:real_precision_bytes) { "\x10\xa6\x00\x00\x00\x10\x00\x10".b }
  let(:scaling_mode_bytes) { "\x20\x26\x00\x00\x00\x01\x00\x00".b }

  def parameter(document, name)
    element = document.elements.find { |candidate| candidate.name == name }
    element&.parameters
  end

  describe "the element framing" do
    it "writes BEGIN METAFILE with a one-octet string count" do
      expect(CgmFixtures.minimal).to start_with("\x00\x29\x08eikogram".b)
    end

    it "writes METAFILE VERSION as class 1, identifier 1" do
      expect(CgmFixtures.minimal).to include("\x10\x22\x00\x01".b)
    end

    it "writes VDC TYPE as class 1, identifier 3" do
      expect(CgmFixtures.minimal).to include("\x10\x62\x00\x00".b)
    end

    it "writes REAL PRECISION fixed-point 16.16 as class 1, identifier 5" do
      expect(CgmFixtures.minimal).to include(real_precision_bytes)
    end

    it "writes INDEX PRECISION as class 1, identifier 6" do
      expect(CgmFixtures.minimal).to include("\x10\xc2\x00\x10".b)
    end

    it "writes COLOUR PRECISION as class 1, identifier 7" do
      expect(CgmFixtures.minimal).to include("\x10\xe2\x00\x08".b)
    end

    it "writes FONT LIST as class 1, identifier 13" do
      expect(CgmFixtures.minimal).to include("\x11\xba\x09Helvetica".b)
    end

    it "writes CHARACTER CODING ANNOUNCER as class 1, identifier 15" do
      expect(CgmFixtures.minimal).to include("\x11\xe2\x00\x00".b)
    end

    it "writes SCALING MODE as class 2, identifier 1" do
      expect(CgmFixtures.minimal).to include(scaling_mode_bytes)
    end

    it "writes COLOUR SELECTION MODE as class 2, identifier 2" do
      expect(CgmFixtures.minimal).to include("\x20\x42\x00\x01".b)
    end

    it "writes LINE WIDTH SPECIFICATION MODE as class 2, identifier 3" do
      expect(CgmFixtures.minimal).to include("\x20\x62\x00\x00".b)
    end

    it "writes CLIP RECTANGLE as class 3, identifier 5" do
      expect(CgmFixtures.minimal).to include("\x30\xa8".b)
    end

    it "writes POLYLINE as class 4, identifier 1" do
      expect(CgmFixtures.minimal).to include("\x40\x2c".b)
    end

    it "writes TEXT as class 4, identifier 4" do
      expect(CgmFixtures.minimal).to include("\x40\x8a".b)
    end

    it "pads an odd parameter list with one null octet" do
      colour = document.elements.find do |element|
        element.name == "LINE COLOUR"
      end
      expect(colour.octets).to eq("\xff\x00\x00".b)
      expect(colour.wire.bytesize).to eq(6)
    end
  end

  describe "the parsed document" do
    it "uses COLOUR INDEX PRECISION for the maximum and picture colours" do
      builder = CgmBuilder.new.begin_metafile("indexed")
      builder.element(1, 8, "\x00\x10".b)
      builder.element(1, 9, "\xff\xff".b)
      builder.begin_picture("P").begin_picture_body
      builder.element(5, 4, "\x01\x23".b)
      builder.end_picture.end_metafile
      parsed = Eikogram::Cgm.parse(builder.octets)
      expect(parsed).to be_valid
      expect(parameter(parsed, "MAXIMUM COLOUR INDEX").value).to eq(65_535)
      expect(parameter(parsed, "LINE COLOUR").value).to eq(0x0123)
    end

    it "reads the metafile header and descriptors" do
      expect(document).to be_valid
      expect(document.version).to eq(1)
      expect(document.vdc_type).to eq(:integer)
      expect(document.font_list).to eq(["Helvetica", "Times New Roman"])
      expect(document.character_coding_announcer).to eq(:basic_7_bit)
    end

    it "reads the picture boundaries and the VDC extent" do
      expect(document.pictures.size).to eq(1)
      picture = document.pictures.first
      expect(picture.name).to eq("picture 1")
      expect(picture.vdc_extent.first_corner.to_h).to eq({ x: 0, y: 0 })
      expect(picture.vdc_extent.second_corner.to_h).to eq({ x: 1000, y: 1000 })
    end

    it "types POLYLINE and POLYGON as point lists" do
      expect(parameter(document, "POLYLINE").points.map(&:to_h))
        .to eq([{ x: 10, y: 10 }, { x: 100, y: 10 }, { x: 100, y: 100 }])
      expect(parameter(document, "POLYGON").points.map(&:to_h))
        .to eq([{ x: 200, y: 200 }, { x: 300, y: 200 }, { x: 250, y: 300 }])
    end

    it "types RECTANGLE as two corners" do
      extent = parameter(document, "RECTANGLE")
      expect(extent.first_corner.to_h).to eq({ x: 400, y: 400 })
      expect(extent.second_corner.to_h).to eq({ x: 480, y: 480 })
    end

    it "types CIRCLE as a centre and a radius" do
      circle = parameter(document, "CIRCLE")
      expect(circle.centre.to_h).to eq({ x: 600, y: 600 })
      expect(circle.radius).to eq(60)
    end

    it "types ELLIPSE as a centre and two conjugate diameter endpoints" do
      ellipse = parameter(document, "ELLIPSE")
      expect(ellipse.centre.to_h).to eq({ x: 700, y: 700 })
      expect(ellipse.conjugate_diameter_endpoints.map(&:to_h))
        .to eq([{ x: 730, y: 700 }, { x: 700, y: 730 }])
    end

    it "types TEXT as a position, a final flag and a string" do
      text = parameter(document, "TEXT")
      expect(text.position.to_h).to eq({ x: 800, y: 800 })
      expect(text.final_flag).to eq(:final)
      expect(text.characters).to eq("CGM")
    end

    it "types LINE TYPE, LINE WIDTH and a direct LINE COLOUR" do
      expect(parameter(document, "LINE TYPE").value).to eq(4)
      width = parameter(document, "LINE WIDTH")
      expect(width).to have_attributes(value: 5, mode: :absolute)
      expect(parameter(document, "LINE COLOUR"))
        .to have_attributes(mode: :direct, value: [255, 0, 0])
    end
  end

  describe "a corrupt metafile" do
    it "keeps the last valid colour index width after an invalid declaration" do
      builder = CgmBuilder.new.begin_metafile("indexed")
      builder.element(1, 8, "\x00\x10".b)
      builder.element(1, 8, "\x00\x0c".b)
      builder.element(1, 9, "\x01\xff".b)
      builder.end_metafile
      parsed = Eikogram::Cgm.parse(builder.octets)
      expect(parsed.errors.map(&:class)).to eq([Eikogram::Cgm::BadLength])
      expect(parsed.errors.first.message).to include("COLOUR INDEX PRECISION")
      expect(parameter(parsed, "MAXIMUM COLOUR INDEX").value).to eq(511)
    end

    it "reports an element header that the metafile cuts in half" do
      parsed = Eikogram::Cgm.parse("\x00".b)
      expect(parsed).to be_empty
      expect(parsed.errors.first).to be_a(Eikogram::Cgm::TruncatedElement)
      expect(parsed.errors.first.offset).to eq(0)
      expect(parsed.errors).to include(an_instance_of(Eikogram::Cgm::MissingEnd))
    end

    it "reports parameter data that the metafile cuts short" do
      parsed = Eikogram::Cgm.parse(CgmFixtures.minimal.byteslice(0, 8))
      expect(parsed.elements).to be_empty
      expect(parsed.errors.first).to be_a(Eikogram::Cgm::TruncatedElement)
      expect(parsed.errors).to include(an_instance_of(Eikogram::Cgm::MissingEnd))
    end

    it "reports an element stream that ends without END METAFILE" do
      octets = CgmFixtures.framing
      parsed = Eikogram::Cgm.parse(octets.byteslice(0, octets.bytesize - 2))
      expect(parsed.errors.map(&:class)).to eq([Eikogram::Cgm::MissingEnd])
      expect(parsed.elements.last.name).to eq("END PICTURE")
    end

    it "reports an empty metafile as an element stream without END METAFILE" do
      parsed = Eikogram::Cgm.parse("".b)
      expect(parsed.elements).to be_empty
      expect(parsed.errors.map(&:class)).to eq([Eikogram::Cgm::MissingEnd])
    end

    it "reports a long-form element whose partition length is missing" do
      parsed = Eikogram::Cgm.parse("\x40\x3f".b)
      expect(parsed.errors.first).to be_a(Eikogram::Cgm::TruncatedElement)
    end

    it "reports a partitioned element whose padding octet is missing" do
      parsed = Eikogram::Cgm.parse("\x40\x3f\x80\x03\x00\x01\x00".b)
      expect(parsed.errors.first).to be_a(Eikogram::Cgm::TruncatedElement)
      expect(parsed.errors.first.message).to include("padding")
    end

    it "retains an element whose string count overruns its parameter list" do
      builder = CgmBuilder.new
      builder.append("\x00\x2a\xc8abcdefghi".b)
      parsed = Eikogram::Cgm.parse(builder.octets)
      element = parsed.elements.first
      expect(parsed.errors.first).to be_a(Eikogram::Cgm::BadLength)
      expect(element.name).to eq("BEGIN METAFILE")
      expect(element.parameters).to be_a(Eikogram::Cgm::Parameters::Raw)
      expect(element.wire.bytesize).to eq(12)
    end

    it "retains a point list that leaves octets over" do
      builder = CgmBuilder.new
      builder.element(4, 1, "\x00\x01\x00\x02\x99".b)
      parsed = Eikogram::Cgm.parse(builder.octets)
      element = parsed.elements.first
      expect(parsed.errors.first).to be_a(Eikogram::Cgm::BadLength)
      expect(element.name).to eq("POLYLINE")
      expect(element.parameters.octets).to eq("\x00\x01\x00\x02\x99".b)
    end

    it "reports a precision that the standard does not admit" do
      builder = CgmBuilder.new
      builder.element(1, 4, "\x00\x0c".b)
      builder.element(1, 3, "\x00\x00".b)
      parsed = Eikogram::Cgm.parse(builder.octets)
      expect(parsed.errors.first).to be_a(Eikogram::Cgm::BadLength)
      expect(parsed.errors.first.message).to include("INTEGER PRECISION")
    end

    it "keeps the previous precision when a precision element is invalid" do
      builder = CgmBuilder.new
      builder.element(1, 4, "\x00\x0c".b)
      builder.element(1, 3, "\x00\x00".b)
      parsed = Eikogram::Cgm.parse(builder.octets)
      last = parsed.elements.last
      expect(last.parameters).to have_attributes(vdc_type: :integer)
    end

    corrupt_octets = [
      "\x00".b,
      "\x40\x3f".b,
      "\x40\x3f\x80\x03\x00\x01\x00".b,
      "\x00\x29\xc8abcdefgh".b,
      CgmFixtures.minimal.byteslice(0, 8),
      CgmFixtures.framing.byteslice(0, CgmFixtures.framing.bytesize - 2),
    ]
    corrupt_octets.each_with_index do |octets, index|
      it "returns a document with typed errors for corrupt case #{index}" do
        parsed = Eikogram::Cgm.parse(octets)
        expect(parsed).to be_a(Eikogram::Cgm::Document)
        expect(parsed.errors).to all(be_a(Eikogram::Cgm::Error))
      end
    end
  end
end
