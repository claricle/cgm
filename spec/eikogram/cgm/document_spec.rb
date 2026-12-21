# frozen_string_literal: true

require "spec_helper"

RSpec.describe Eikogram::Cgm::Document do
  let(:document) { Eikogram::Cgm.parse(CgmFixtures.minimal) }

  it "counts the elements by class and identifier" do
    census = document.census
    expect(census[0]).to eq({ 1 => 1, 2 => 1, 3 => 1, 4 => 1, 5 => 1 })
    expect(census[1]).to eq({ 1 => 1, 3 => 1, 4 => 1, 5 => 1,
                              6 => 1, 7 => 1, 10 => 1, 12 => 1 })
    expect(census[4]).to eq({ 1 => 1, 4 => 1, 7 => 1, 11 => 1, 12 => 1,
                              17 => 1 })
    expect(document.count).to eq(28)
  end

  it "walks the elements in stream order" do
    expect(document.map(&:name).first(4))
      .to eq(["BEGIN METAFILE", "METAFILE VERSION", "VDC TYPE",
              "INTEGER PRECISION"])
    expect(document.first.class_name).to eq("Delimiter")
    expect(document.to_a.last.class_name).to eq("Delimiter")
  end

  it "exposes the picture boundaries" do
    picture = document.pictures.first
    expect(picture.start_index).to eq(9)
    expect(picture.end_index).to eq(26)
    expect(document.elements[picture.start_index].name).to eq("BEGIN PICTURE")
    expect(document.elements[picture.end_index].name).to eq("END PICTURE")
  end

  it "exposes the VDC extent of each picture" do
    expect(document.vdc_extents.size).to eq(1)
    expect(document.vdc_extents.first.second_corner.to_h).to eq({ x: 1000,
                                                                  y: 1000 })
  end

  it "exposes the font list and the coding announcer" do
    expect(document.font_list).to eq(["Helvetica", "Times New Roman"])
    expect(document.character_coding_announcer).to eq(:basic_7_bit)
    expect(document.version).to eq(1)
  end

  it "returns an empty analysis when the first element fails" do
    broken = Eikogram::Cgm.parse("\x00".b)
    expect(broken.pictures).to eq([])
    expect(broken.font_list).to eq([])
    expect(broken.version).to be_nil
    expect(broken.vdc_type).to eq(:integer)
    expect(broken).not_to be_valid
  end

  it "serializes the document as the binary wire image" do
    expect(document.to_binary).to eq(CgmFixtures.minimal)
  end

  describe "the round-trip invariant" do
    fixtures = %i[minimal precision_switch real_vdc floating_vdc framing]

    fixtures.each do |fixture|
      it "reproduces the #{fixture} fixture byte for byte" do
        octets = CgmFixtures.public_send(fixture)
        expect(Eikogram::Cgm.parse(octets).to_binary).to eq(octets)
      end
    end

    it "reproduces a metafile whose elements span several partitions" do
      octets = CgmFixtures.framing
      parsed = Eikogram::Cgm.parse(octets)
      expect(parsed.to_binary).to eq(octets)
      expect(parsed.errors).to be_empty
    end
  end
end
