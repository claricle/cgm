# frozen_string_literal: true

# The synthetic metafiles that the specifications parse. Every fixture is
# built octet by octet, and no third-party metafile participates in the
# suite.
module CgmFixtures
  module_function

  # The complete drawing surface at the default precisions: header,
  # descriptors, one picture with descriptors, primitives and attributes, and
  # the end elements.
  def minimal
    CgmBuilder.new.tap do |builder|
      builder.begin_metafile("eikogram")
      builder.metafile_version(1)
      builder.vdc_type(:integer)
      builder.integer_precision(16)
      builder.real_precision(0, 16, 16)
      builder.index_precision(16)
      builder.colour_precision(8)
      builder.font_list("Helvetica", "Times New Roman")
      builder.character_coding_announcer(0)
      builder.begin_picture("picture 1")
      builder.scaling_mode(0, 1)
      builder.colour_selection_mode(:direct)
      builder.line_width_specification_mode(:absolute)
      builder.vdc_extent(0, 0, 1000, 1000)
      builder.clip_rectangle(0, 0, 1000, 1000)
      builder.clip_indicator(true)
      builder.begin_picture_body
      builder.line_type(4)
      builder.line_width(5)
      builder.line_colour(255, 0, 0)
      builder.polyline([[10, 10], [100, 10], [100, 100]])
      builder.polygon([[200, 200], [300, 200], [250, 300]])
      builder.rectangle(400, 400, 480, 480)
      builder.circle(600, 600, 60)
      builder.ellipse([700, 700], [730, 700], [700, 730])
      builder.text(800, 800, "CGM", final: true)
      builder.end_picture
      builder.end_metafile
    end.octets
  end

  # A metafile in which the integer and the index precision switch
  # mid-stream, and in which a second picture proves that the VDC precision
  # takes its default again at BEGIN PICTURE.
  def precision_switch
    CgmBuilder.new.tap do |builder|
      builder.begin_metafile("precision")
      builder.metafile_version(1)
      builder.integer_precision(8)
      builder.character_coding_announcer(0)
      builder.integer_precision(16)
      builder.index_precision(8)
      builder.begin_picture("switch")
      builder.vdc_extent(0, 0, 1000, 1000)
      builder.begin_picture_body
      builder.line_type(5)
      builder.polyline([[1, 2], [3, 4]])
      builder.vdc_integer_precision(8)
      builder.polyline([[5, 6], [7, 8]])
      builder.vdc_integer_precision(32)
      builder.polyline([[9, 10]])
      builder.end_picture
      builder.begin_picture("reset")
      builder.vdc_extent(0, 0, 1000, 1000)
      builder.begin_picture_body
      builder.polyline([[1, 1]])
      builder.end_picture
      builder.end_metafile
    end.octets
  end

  # A metafile whose virtual device coordinates are fixed-point reals.
  def real_vdc
    CgmBuilder.new.tap do |builder|
      builder.begin_metafile("real")
      builder.metafile_version(1)
      builder.vdc_type(:real)
      builder.begin_picture("real vdc")
      builder.begin_picture_body
      builder.circle(1.5, -2.0, 0.5)
      builder.end_picture
      builder.end_metafile
    end.octets
  end

  # A metafile whose virtual device coordinates are floating-point reals of
  # the binary32 form.
  def floating_vdc
    CgmBuilder.new.tap do |builder|
      builder.begin_metafile("float")
      builder.metafile_version(1)
      builder.vdc_type(:real)
      builder.vdc_real_precision(1, 8, 23)
      builder.begin_picture("floating")
      builder.begin_picture_body
      builder.circle(1.0, 2.0, 0.5)
      builder.end_picture
      builder.end_metafile
    end.octets
  end

  # Long-form framing: a single partition of 32 octets, a parameter list
  # that is split across two partitions and padded, and a font list whose
  # long string form carries a 300-character name.
  def framing
    CgmBuilder.new.tap do |builder|
      builder.begin_metafile("framing")
      builder.metafile_version(1)
      builder.font_list("f" * 300)
      builder.begin_picture("framing")
      builder.vdc_extent(0, 0, 100, 100)
      builder.begin_picture_body
      builder.partitioned_element(4, 1,
                                  ["\x00\x01\x00".b, "\x02\x00\x03\x00\x00".b])
      builder.polyline((0...8).map { |index| [index, index] })
      builder.end_picture
      builder.end_metafile
    end.octets
  end
end
