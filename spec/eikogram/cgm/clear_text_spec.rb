# frozen_string_literal: true

require "spec_helper"

RSpec.describe Eikogram::Cgm::ClearText do
  let(:sample) { ClearTextFixtures.sample }

  def element(document, element_class, identifier)
    document.elements.find do |candidate|
      [candidate.element_class,
       candidate.identifier] == [element_class, identifier]
    end
  end

  def parse_error(text)
    Eikogram::Cgm.parse_cleartext(text)
    nil
  rescue Eikogram::Cgm::ClearTextError => e
    e
  end

  def parse_outcome(text)
    Eikogram::Cgm.parse_cleartext(text)
    :parsed
  rescue Eikogram::Cgm::ClearTextError
    :clear_text_error
  end

  def sample_pairs
    [[0, 1], [1, 1], [1, 2], [1, 7], [1, 3], [1, 4], [1, 6], [1, 5],
     [0, 3], [2, 2], [2, 6], [2, 3], [2, 5], [0, 4], [5, 4], [5, 3],
     [5, 2], [4, 1], [4, 7], [5, 22], [5, 23], [5, 30], [5, 29], [5, 28],
     [5, 27], [4, 11], [4, 12], [4, 17], [5, 14], [5, 15], [5, 16],
     [5, 18], [5, 17], [4, 4], [0, 5], [0, 2]]
  end

  describe "parsing the sample metafile" do
    let(:document) { Eikogram::Cgm.parse_cleartext(sample) }

    it "records the clear-text encoding and the parsed elements" do
      expect(document.encoding).to eq(:clear_text)
      expect(document.elements.size).to eq(36)
      expect(document).to be_valid
    end

    it "walks the elements in the order of the text" do
      pairs = document.elements.map do |item|
        [item.element_class, item.identifier]
      end
      expect(pairs).to eq(sample_pairs)
    end

    it "decodes the doubled-quote escape of the metafile description" do
      description = element(document, 1, 2)
      expect(description.parameters.value)
        .to eq("Murphy's Law: \"If it can go wrong, it will.\"")
    end

    it "exposes the picture and typed parameters through the document" do
      expect(document.pictures.map(&:name)).to eq(["P"])
      expect(document.vdc_extents.first.second_corner.to_h)
        .to eq({ x: 200, y: 100 })
      expect(element(document, 4, 4).parameters.characters).to eq("hi")
      expect(element(document, 5, 22).parameters.meaning).to eq(:solid)
      expect(document.version).to eq(1)
    end

    it "carries typed parameters of the polygon and rectangle" do
      polygon = element(document, 4, 7).parameters
      expect(polygon.points.map(&:to_h))
        .to eq([{ x: 20, y: 10 }, { x: 60, y: 10 }, { x: 60, y: 50 },
                { x: 20, y: 50 }])
      rectangle = element(document, 4, 11).parameters
      expect(rectangle.second_corner.to_h).to eq({ x: 160, y: 70 })
    end
  end

  describe "the canonical clear-text serializer" do
    it "stabilizes after one serialization and preserves the octets" do
      document = Eikogram::Cgm.parse_cleartext(sample)
      serialized = document.to_cleartext
      reparsed = Eikogram::Cgm.parse_cleartext(serialized)
      expect(reparsed.to_cleartext).to eq(serialized)
      expect(reparsed.elements.map(&:octets))
        .to eq(document.elements.map(&:octets))
      expect(reparsed.elements.map(&:name))
        .to eq(document.elements.map(&:name))
    end

    it "serializes a binary document into clear text" do
      binary = Eikogram::Cgm.parse(CgmFixtures.minimal)
      reparsed = Eikogram::Cgm.parse_cleartext(binary.to_cleartext)
      expect(reparsed.elements.map(&:octets))
        .to eq(binary.elements.map(&:octets))
      expect(reparsed.elements.map(&:name))
        .to eq(binary.elements.map(&:name))
    end

    fixtures = %i[minimal precision_switch real_vdc floating_vdc framing]
    fixtures.each do |fixture|
      it "round-trips the binary #{fixture} fixture through clear text" do
        binary = Eikogram::Cgm.parse(CgmFixtures.public_send(fixture))
        reparsed = Eikogram::Cgm.parse_cleartext(binary.to_cleartext)
        expect(reparsed.elements.map(&:octets))
          .to eq(binary.elements.map(&:octets))
        expect(reparsed.to_cleartext).to eq(binary.to_cleartext)
      end
    end
  end

  describe "the shared element model" do
    it "carries canonical binary framing that the binary parser reads" do
      document = Eikogram::Cgm.parse_cleartext(sample)
      binary = Eikogram::Cgm.parse(document.to_binary)
      expect(binary).to be_valid
      expect(binary.elements.map(&:name)).to eq(document.elements.map(&:name))
      expect(binary.elements.map(&:octets))
        .to eq(document.elements.map(&:octets))
    end
  end

  describe "precision switches" do
    let(:indexed_text) do
      <<~CGM
        BEGMF 'indexed';
        COLRINDEXPREC 16;
        MAXCOLRINDEX 65535;
        COLRVALUEEXT 0 0 0 100 100 100;
        FONTLIST 'Helvetica';
        CHARSETLIST STD94 'A';
        NAMEPREC 8;
        ENDMF;
      CGM
    end

    it "round-trips wide colour indices independently of colour components" do
      document = Eikogram::Cgm.parse_cleartext(indexed_text)
      expect(element(document, 1, 9).octets.bytes).to eq([255, 255])
      expect(element(document, 1, 10).octets.bytes)
        .to eq([0, 0, 0, 100, 100, 100])
      expect(element(document, 1, 16).parameters.bits).to eq(8)
      expect(Eikogram::Cgm.parse(document.to_binary).to_cleartext)
        .to eq(indexed_text)
    end

    it "narrows a POLYLINE to four octets at an 8-bit VDC precision" do
      document = Eikogram::Cgm.parse_cleartext(ClearTextFixtures.precision_eight)
      line = element(document, 4, 1)
      expect(line.octets.bytes).to eq([1, 2, 3, 4])
      expect(line.parameters.points.map(&:to_h))
        .to eq([{ x: 1, y: 2 }, { x: 3, y: 4 }])
    end

    it "keeps a POLYLINE at eight octets at a 16-bit VDC precision" do
      document = Eikogram::Cgm.parse_cleartext(ClearTextFixtures.precision_sixteen)
      line = element(document, 4, 1)
      expect(line.octets.bytes).to eq([0, 1, 0, 2, 0, 3, 0, 4])
    end
  end

  describe "real VDC coordinates" do
    it "round-trips fixed-point coordinates through the serializer" do
      document = Eikogram::Cgm.parse_cleartext(ClearTextFixtures.real_vdc)
      extent = element(document, 2, 6).parameters
      expect(extent.second_corner.to_h)
        .to eq({ x: Rational(21, 2), y: Rational(17, 4) })
      serialized = document.to_cleartext
      expect(Eikogram::Cgm.parse_cleartext(serialized).to_cleartext)
        .to eq(serialized)
    end
  end

  describe "comments, continuations and based integers" do
    it "accepts underscores, continuations, escapes and based literals" do
      document = Eikogram::Cgm.parse_cleartext(ClearTextFixtures.comments_and_escapes)
      expect(document).to be_valid
      expect(document.version).to eq(1)
      expect(element(document, 4, 4).parameters.characters).to eq("a~b'c")
      expect(element(document, 4, 1).parameters.points.last.to_h)
        .to eq({ x: 1, y: 1 })
    end
  end

  describe "malformed input" do
    it "reports clear-text faults as Eikogram::Cgm::Error with offsets" do
      error = parse_error("NOSUCH 1;")
      expect(error).to be_a(Eikogram::Cgm::ClearTextError)
      expect(error).to be_a(Eikogram::Cgm::Error)
      expect(error.offset).to eq(0)
    end

    ClearTextFixtures.malformed_cases.each do |input, code, offset|
      it "reports #{code} at byte #{offset}" do
        error = parse_error(input)
        expect(error.code).to eq(code)
        expect(error.offset).to eq(offset)
        expect(error.message).to include("byte #{offset}")
      end
    end
  end

  describe "arbitrary input" do
    it "never raises anything other than ClearTextError on fixed seeds" do
      outcomes = ClearTextFixtures.fuzz_seeds.map do |seed|
        parse_outcome(seed)
      end
      expect(outcomes).to all(satisfy { |value| valid_outcome?(value) })
    end

    it "never panics on deterministic pseudo-random bytes" do
      outcomes = ClearTextFixtures.random_inputs.map do |bytes|
        parse_outcome(bytes)
      end
      expect(outcomes).to all(satisfy { |value| valid_outcome?(value) })
    end
  end

  def valid_outcome?(value)
    %i[parsed clear_text_error].include?(value)
  end
end
