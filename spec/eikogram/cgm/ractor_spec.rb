# frozen_string_literal: true

require "spec_helper"

# The context architecture. GLOBAL READ-ONLY content — the element inventory
# and catalogue, the enumerated vocabularies, the clear-text name tables, the
# WebCGM profile tables — is built once, deep-frozen with
# Ractor.make_shareable and shared with every Ractor. CONTEXT content
# (Eikogram::Cgm::Context) is per Ractor and never shared.
#
# A Ractor.new block cannot reference the example context, so the gem's
# constants are spelled out inside the blocks.
# rubocop:disable-next RSpec/DescribeClass
RSpec.describe "Eikogram::Cgm context architecture" do
  # Ruby < 3.4 raises Ractor::UnsafeError when a worker Ractor autoloads a
  # constant, so every constant the worker blocks name is loaded in the main
  # Ractor first.
  # rubocop:disable-next RSpec/BeforeAfterAll
  before(:all) do
    Eikogram::Cgm.context
    Eikogram::Cgm::Catalogue.specs
    Eikogram::Cgm.parse(CgmFixtures.minimal)
    Eikogram::Cgm.parse_cleartext(ClearTextFixtures.sample)
    Eikogram::Cgm::WebCGM.validate(Eikogram::Cgm.parse(WebCGMFixtures.valid))
  end

  describe "context (CONTEXT state)" do
    it "gives the main Ractor and a worker Ractor different contexts" do
      worker = Ractor.new { Eikogram::Cgm.context.object_id }
      main = Eikogram::Cgm.context

      expect(Eikogram::Cgm.context).to be(main)
      expect(ractor_result(worker)).not_to eq(main.object_id)
    end

    it "memoizes a value once per Ractor, and separately in another Ractor" do
      ids = ractor_result(Ractor.new do
        first = Eikogram::Cgm.context.memo(:spec_probe) { [] }
        [first.object_id,
         Eikogram::Cgm.context.memo(:spec_probe) { [] }.object_id]
      end)

      expect(ids.first).to eq(ids.last)
      expect(Eikogram::Cgm.context.memo(:spec_probe) { [] }).to be_an(Array)
    end

    it "answers main_ractor? for the main and a worker Ractor" do
      worker = Ractor.new { Eikogram::Cgm.main_ractor? }

      expect(Eikogram::Cgm.main_ractor?).to be(true)
      expect(ractor_result(worker)).to be(false)
    end
  end

  describe "element catalogue (GLOBAL READ-ONLY)" do
    it "publishes a deep-frozen shareable catalogue" do
      specs = Eikogram::Cgm::Catalogue.specs

      expect(specs).to be_frozen
      expect(specs).not_to be_empty
      expect(specs.values).to all(be_frozen)
      expect(Ractor.shareable?(specs)).to be(true)
      expect(Eikogram::Cgm::Catalogue::SPECS).to be(specs)
    end

    it "keeps the catalogue off the class instance variables" do
      expect(Eikogram::Cgm::Catalogue.instance_variables).to be_empty
    end

    it "gives a worker Ractor the catalogue the main Ractor published" do
      worker = Ractor.new do
        [Eikogram::Cgm::Catalogue.specs.object_id,
         Eikogram::Cgm::Catalogue.name(4, 1),
         Eikogram::Cgm::Catalogue.specs.size]
      end
      result = ractor_result(worker)

      expect(result[0]).to eq(Eikogram::Cgm::Catalogue.specs.object_id)
      expect(result[1]).to eq("POLYLINE")
      expect(result[2]).to eq(Eikogram::Cgm::Catalogue::Inventory::ENTRIES.size)
    end

    it "gives a worker Ractor that arrives first its own frozen copy" do
      worker = Ractor.new do
        specs = Eikogram::Cgm.read_only(
          Eikogram::Cgm::State, :SPEC_WORKER_PROBE
        ) { %w[a].freeze }

        [specs, specs.equal?(Eikogram::Cgm.read_only(
          Eikogram::Cgm::State, :SPEC_WORKER_PROBE
        ) { %w[b].freeze })]
      end

      expect(ractor_result(worker)).to eq([%w[a], true])
      expect(Eikogram::Cgm::State.const_defined?(:SPEC_WORKER_PROBE, false))
        .to be(false)
    end
  end

  describe "the public API in a worker Ractor" do
    it "parses a binary metafile and validates it against WebCGM 2.1" do
      worker = Ractor.new(WebCGMFixtures.valid) do |octets|
        document = Eikogram::Cgm.parse(octets)
        report = Eikogram::Cgm::WebCGM.validate(document)
        [document.valid?, document.pictures.size, document.census,
         report.valid?, document.to_binary]
      end
      result = ractor_result(worker)

      expect(result[0]).to be(true)
      expect(result[1]).to eq(1)
      expect(result[2]).to eq(Eikogram::Cgm.parse(WebCGMFixtures.valid).census)
      expect(result[3]).to be(true)
      expect(result[4]).to eq(WebCGMFixtures.valid)
    end

    it "parses and serializes clear text" do
      worker = Ractor.new(ClearTextFixtures.sample) do |text|
        document = Eikogram::Cgm.parse_cleartext(text)
        [document.encoding, document.elements.size, document.to_cleartext]
      end
      document = Eikogram::Cgm.parse_cleartext(ClearTextFixtures.sample)
      result = ractor_result(worker)

      expect(result[0]).to eq(:clear_text)
      expect(result[1]).to eq(document.elements.size)
      expect(result[2]).to eq(document.to_cleartext)
    end

    it "applies the precision transitions in a worker Ractor" do
      worker = Ractor.new(CgmFixtures.precision_switch) do |octets|
        document = Eikogram::Cgm.parse(octets)
        document.elements.select { |element| element.name == "LINE TYPE" }
          .map { |element| element.parameters.value }
      end

      expect(ractor_result(worker)).to eq([5])
    end
  end

  describe "frozen data constants (GLOBAL READ-ONLY)" do
    it "keeps every constant of the gem shareable" do
      unshareable = []
      seen = {}.compare_by_identity
      collect_constants(Eikogram::Cgm, unshareable, seen)

      expect(unshareable).to be_empty
    end

    def collect_constants(mod, found, seen)
      return unless mod.is_a?(Module) && !seen[mod]

      seen[mod] = true
      mod.constants(false).each do |name|
        collect_constant(mod, name, found, seen)
      end
    end

    def collect_constant(mod, name, found, seen)
      value = mod.const_get(name, false)
      return collect_constants(value, found, seen) if value.is_a?(Module)

      found << "#{mod}::#{name}" unless Ractor.shareable?(value)
    end
  end
end
