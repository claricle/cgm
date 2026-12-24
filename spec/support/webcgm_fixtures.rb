# frozen_string_literal: true

# WebCGM 2.1 binary metafiles for the specifications, built octet by octet
# with the binary builder. Each fixture mirrors one scenario of the
# reference profile-validation test suite.
module WebCGMFixtures
  DESCRIPTION = "ProfileId:WebCGM ProfileEd:2.1 ColourClass:colour"

  module_function

  def build_prefix(builder, version: 1, description: DESCRIPTION,
                   coding: 1, scaling: 1)
    builder.begin_metafile("webcgm")
    builder.metafile_version(version)
    builder.metafile_description(description)
    builder.element(1, 11, builder.encode_string("DRAWINGPLUS"))
    builder.character_coding_announcer(coding)
    yield builder if block_given?
    builder.begin_picture("P")
    builder.scaling_mode(scaling, 1)
    builder.vdc_extent(0, 0, 100, 100)
    builder.begin_picture_body
    builder
  end

  def finish(builder)
    builder.end_picture
    builder.end_metafile
    builder.octets
  end

  def prefix(version: 1, description: DESCRIPTION, coding: 1, scaling: 1)
    build_prefix(
      CgmBuilder.new, version: version, description: description,
                      coding: coding, scaling: scaling
    )
  end

  def valid
    builder = prefix
    builder.colour_selection_mode(:direct)
    builder.line_colour(255, 0, 0)
    builder.polyline([[1, 1], [10, 10]])
    finish(builder)
  end

  def minimal
    builder = CgmBuilder.new
    builder.begin_metafile("m")
    builder.end_metafile
    builder.octets
  end

  def no_begin
    builder = CgmBuilder.new
    builder.metafile_version(1)
    builder.metafile_description(DESCRIPTION)
    builder.element(1, 11, builder.encode_string("DRAWINGPLUS"))
    builder.character_coding_announcer(1)
    builder.begin_picture("P")
    builder.scaling_mode(1, 1)
    builder.begin_picture_body
    finish(builder)
  end

  def bad_keywords
    builder = prefix(description: "ProfileId:Other ProfileEd:2.0 " \
                                  "ColourClass:greyscale")
    finish(builder)
  end

  def unsupported_version
    builder = prefix(version: 5)
    builder.element(0, 8, "")
    builder.element(0, 9, "")
    finish(builder)
  end

  def version_required
    builder = prefix(version: 1)
    builder.element(0, 8, "")
    builder.element(0, 9, "")
    finish(builder)
  end

  def prohibited_elements
    builder = prefix
    builder.text(0, 0, "hi")
    builder.element(4, 10, builder.encode_integer(1) +
                             builder.encode_point(0, 0))
    builder.element(2, 8, builder.encode_point(0, 0) +
                           builder.encode_point(1, 1))
    builder.element(5, 1, builder.encode_integer(1))
    builder.element(7, 1, builder.encode_integer(1))
    finish(builder)
  end

  def two_pictures
    builder = CgmBuilder.new
    builder.append(valid.byteslice(0, valid.bytesize - 2))
    builder.begin_picture("P2")
    builder.begin_picture_body
    builder.end_picture
    builder.end_metafile
    builder.octets
  end

  def primitive_outside_picture
    builder = prefix
    builder.polyline([[1, 1], [10, 10]])
    builder.end_picture
    builder.polyline([[1, 1], [10, 10]])
    builder.end_metafile
    builder.octets
  end

  def bad_scaling_and_coding
    builder = prefix(coding: 0, scaling: 0)
    finish(builder)
  end

  def zero_width_extent
    builder = prefix
    builder.vdc_extent(0, 0, 0, 100)
    finish(builder)
  end

  def zero_height_clip
    builder = prefix
    builder.clip_rectangle(0, 0, 100, 0)
    finish(builder)
  end

  def bad_integer_precision
    builder = prefix
    builder.element(1, 4, builder.encode_integer(8))
    finish(builder)
  end

  def geometric_pattern
    builder = prefix
    builder.element(5, 22, builder.encode_integer(5))
    finish(builder)
  end

  def append_text_payload(builder)
    builder.encode_point(0, 0) + builder.encode_integer(1) +
      builder.encode_string("hi")
  end

  def text_without_lists
    builder = prefix
    builder.element(4, 6, append_text_payload(builder))
    finish(builder)
  end

  def text_with_lists
    builder = prefix
    builder.font_list("Helvetica")
    builder.element(1, 14, builder.encode_integer(1) +
                            builder.encode_string(""))
    builder.element(4, 6, append_text_payload(builder))
    finish(builder)
  end

  def truncated_end
    octets = valid
    octets.byteslice(0, octets.bytesize - 2)
  end
end
