# Changelog

All notable changes to this project are documented in this file.

## [0.1.0] - 2026-12-14

### Added

- Initial release. The library reads the binary encoding of CGM
  (ISO/IEC 8632-3) into a typed element model: the element framing with its
  short-form and long-form parameter lists, the partition and padding rules,
  the delimiter, metafile descriptor, picture descriptor, control,
  graphical primitive and attribute elements of the core drawing surface,
  and the precision machinery, which changes the octet widths of subsequent
  parameter lists mid-stream.
- The `Cgm::Document` inspection API: the element walker, the census over
  element classes and identifiers, the picture boundaries with their VDC
  extents, the font list, the character coding announcer and the metafile
  version.
- Serialization of a parsed document back to binary, with byte-identical
  round trips as the invariant for every well-formed metafile.

[0.1.0]: https://github.com/claricle/cgm/releases/tag/v0.1.0
