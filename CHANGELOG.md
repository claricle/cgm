# Changelog

All notable changes to this project are documented in this file.

## [Unreleased]

### Added

- The clear-text encoding of CGM (ISO/IEC 8632-4): `Eikogram::Cgm.parse_cleartext` and
  `Eikogram::Cgm::ClearText.parse` read clear-text metafiles into the same typed
  `Eikogram::Cgm::Document` model as the binary path, with comments, quoted strings and
  doubled-delimiter escapes, `~` continuations, based integers, and the full
  precision-switch machinery building canonical binary parameters for each
  element. `Eikogram::Cgm::Document#to_cleartext` and `Eikogram::Cgm::ClearText.serialize` write
  the canonical clear-text serialization. `Eikogram::Cgm::ClearTextError` reports a
  fault code and the byte offset of malformed input.
- `Eikogram::Cgm::Document#encoding` reports `:binary` or `:clear_text`.
- WebCGM 2.1 profile validation: `Eikogram::Cgm::WebCGM.validate(document)` returns a
  `ValidationReport` of typed diagnostics (code, severity, offset, message)
  covering the binary encoding, permitted elements, delimiter structure,
  versions, description keywords, scaling mode, character coding, extents,
  precision values, interior styles and text font/character-set lists.

## [0.1.0] - 2026-12-14

### Added

- Initial release. The library reads the binary encoding of CGM
  (ISO/IEC 8632-3) into a typed element model: the element framing with its
  short-form and long-form parameter lists, the partition and padding rules,
  the delimiter, metafile descriptor, picture descriptor, control,
  graphical primitive and attribute elements of the core drawing surface,
  and the precision machinery, which changes the octet widths of subsequent
  parameter lists mid-stream.
- The `Eikogram::Cgm::Document` inspection API: the element walker, the census over
  element classes and identifiers, the picture boundaries with their VDC
  extents, the font list, the character coding announcer and the metafile
  version.
- Serialization of a parsed document back to binary, with byte-identical
  round trips as the invariant for every well-formed metafile.

[0.1.0]: https://github.com/eikogram/eikogram-cgm-ruby/releases/tag/v0.1.0
