# frozen_string_literal: true

require "spec_helper"

RSpec.describe Eikogram::Cgm::State do
  def elements_named(document, name)
    document.elements.select { |element| element.name == name }
  end

  def circle_of(octets)
    document = Eikogram::Cgm.parse(octets)
    circle = document.elements.find { |element| element.name == "CIRCLE" }
    [document, circle]
  end

  describe "integer and index precision switches" do
    let(:document) { Eikogram::Cgm.parse(CgmFixtures.precision_switch) }

    it "parses the fixture without errors" do
      expect(document).to be_valid
    end

    it "decodes the parameter of a precision element at the previous width" do
      switches = elements_named(document, "INTEGER PRECISION")
      expect(switches.map { |element| element.parameters.bits }).to eq([8, 16])
      expect(switches.map { |element| element.octets.bytesize }).to eq([2, 1])
    end

    it "narrows an enumerated parameter to one octet after the switch" do
      announcer = elements_named(document, "CHARACTER CODING ANNOUNCER").first
      expect(announcer.octets.bytesize).to eq(1)
      expect(announcer.parameters.announcer).to eq(:basic_7_bit)
    end

    it "narrows an index parameter to one octet after the switch" do
      line_type = elements_named(document, "LINE TYPE").first
      expect(line_type.octets.bytesize).to eq(1)
      expect(line_type.parameters.value).to eq(5)
    end

    it "widens the VDC integers between two POLYLINE elements" do
      polylines = elements_named(document, "POLYLINE")
      sizes = polylines.map { |element| element.octets.bytesize }
      points = polylines.map { |element| element.parameters.points.map(&:to_h) }
      expected = [
        [{ x: 1, y: 2 }, { x: 3, y: 4 }],
        [{ x: 5, y: 6 }, { x: 7, y: 8 }],
        [{ x: 9, y: 10 }],
        [{ x: 1, y: 1 }],
      ]

      expect(sizes).to eq([8, 4, 8, 4])
      expect(points).to eq(expected)
    end

    it "takes the VDC precision default again at the next BEGIN PICTURE" do
      last = elements_named(document, "POLYLINE").last
      expect(last.octets.bytesize).to eq(4)
      expect(document.pictures.map(&:name)).to eq(["switch", "reset"])
    end
  end

  describe "real VDC coordinates" do
    it "reads fixed-point 16.16 coordinates exactly" do
      document, circle = circle_of(CgmFixtures.real_vdc)
      expect(document).to be_valid
      expect(circle.parameters.centre.x).to eq(Rational(3, 2))
      expect(circle.parameters.centre.y).to eq(-2)
      expect(circle.parameters.radius).to eq(Rational(1, 2))
      expect(circle.octets)
        .to eq("\x00\x01\x80\x00\xff\xfe\x00\x00\x00\x00\x80\x00".b)
    end

    it "reads binary32 floating-point coordinates" do
      document, circle = circle_of(CgmFixtures.floating_vdc)
      expect(document).to be_valid
      expect(circle.parameters.centre.x).to eq(1.0)
      expect(circle.parameters.centre.y).to eq(2.0)
      expect(circle.parameters.radius).to eq(0.5)
    end
  end
end
