# frozen_string_literal: true

require_relative "lib/eikogram/cgm/version"

Gem::Specification.new do |spec|
  spec.name = "eikogram-cgm"
  spec.version = Eikogram::Cgm::VERSION
  spec.authors = ["Ribose Inc."]
  spec.email = ["open.source@ribose.com"]

  spec.summary = "CGM (ISO/IEC 8632) metafile model: parse, inspect and " \
                 "validate computer graphics metafiles"
  spec.description = <<~HEREDOC
    Eikogram::Cgm is a pure-Ruby model of CGM (Computer Graphics Metafile, ISO/IEC
    8632). It reads the binary encoding of ISO/IEC 8632-3 and the clear-text
    encoding of ISO/IEC 8632-4 into a typed element model with the full
    precision machinery of the standard, exposes an inspection API over the
    parsed document, serializes a parsed metafile back byte for byte or to
    canonical clear text, and validates metafiles against the WebCGM 2.1
    profile.
  HEREDOC

  spec.homepage = "https://github.com/eikogram/eikogram-cgm-ruby"
  spec.license = "BSD-3-Clause"
  spec.required_ruby_version = ">= 3.2.0"

  spec.metadata["homepage_uri"] = spec.homepage
  spec.metadata["source_code_uri"] = "https://github.com/eikogram/eikogram-cgm-ruby/tree/main"
  spec.metadata["changelog_uri"] = "https://github.com/eikogram/eikogram-cgm-ruby/blob/main/CHANGELOG.md"
  spec.metadata["bug_tracker_uri"] = "https://github.com/eikogram/eikogram-cgm-ruby/issues"
  spec.metadata["rubygems_mfa_required"] = "true"

  spec.files = Dir.chdir(__dir__) do
    `git ls-files -z`.split("\x0").reject do |file|
      file == __FILE__ || file.start_with?("spec/", "test/", "bin/", ".github/")
    end
  end
  spec.require_paths = ["lib"]
end
