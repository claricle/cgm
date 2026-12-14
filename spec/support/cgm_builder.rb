# frozen_string_literal: true

# Builds synthetic binary CGM metafiles octet by octet for the
# specifications. The encoders restate the rules of ISO/IEC 8632-3
# independently of the library, so that a specification asserts the parser
# against a second reading of the standard rather than against the output of
# the parser itself.
class CgmBuilder
  LONG_FORM = 31
  CONTINUATION = 0x8000
  PAD = "\x00".b

  SPEC_MODE_VALUES = { absolute: 0, scaled: 1, fractional: 2,
                       millimetre: 3 }.freeze

  attr_reader :octets

  def initialize
    @octets = +""
    @integer_bits = 16
    @index_bits = 16
    @colour_bits = 8
    @colour_index_bits = 8
    @vdc_integer_bits = 16
    @real = [:fixed, 16, 16]
    @vdc_real = [:fixed, 16, 16]
    @vdc_type = :integer
    @colour_mode = :indexed
    @line_width_mode = :scaled
    @marker_size_mode = :scaled
    @edge_width_mode = :scaled
  end

  # -- octet encoders ------------------------------------------------------

  def encode_integer(value, bits: @integer_bits)
    count = bits / 8
    Array.new(count) do |shift|
      (value >> (8 * (count - 1 - shift))) & 0xFF
    end.pack("C*")
  end

  def encode_index(value)
    encode_integer(value, bits: @index_bits)
  end

  def encode_colour_index(value)
    encode_integer(value, bits: @colour_index_bits)
  end

  def encode_component(value)
    encode_integer(value, bits: @colour_bits)
  end

  def encode_real(value, form: @real)
    return encode_fixed(value, form[1], form[2]) if form[0] == :fixed

    encode_floating(value, form[1], form[2])
  end

  # A fixed-point number is a signed whole part followed by an unsigned
  # fraction; the floor of the value carries the sign.
  def encode_fixed(value, whole_bits, fraction_bits)
    rational = Rational(value)
    whole = rational.floor
    fraction = rational - whole
    encode_integer(whole, bits: whole_bits) +
      encode_integer((fraction * (1 << fraction_bits)).to_i,
                     bits: fraction_bits)
  end

  def encode_floating(value, exponent_bits, mantissa_bits)
    [value.to_f].pack((1 + exponent_bits + mantissa_bits) == 32 ? "g" : "G")
  end

  def encode_vdc(value)
    return encode_real(value, form: @vdc_real) if @vdc_type == :real

    encode_integer(value, bits: @vdc_integer_bits)
  end

  def encode_point(first, second)
    encode_vdc(first) + encode_vdc(second)
  end

  def encode_string(value)
    octets = value.b
    return [octets.bytesize].pack("C") + octets if octets.bytesize < 255

    [255].pack("C") + encode_long_string_chunks(octets)
  end

  def encode_long_string_chunks(octets)
    chunks = string_chunks(octets)
    chunks.each_with_index.map do |chunk, index|
      last = index == chunks.size - 1
      word = last ? chunk.bytesize : CONTINUATION | chunk.bytesize
      [word].pack("n") + chunk
    end.join
  end

  def string_chunks(octets)
    chunks = []
    offset = 0
    while offset < octets.bytesize
      chunks << octets.byteslice(offset, 32_767)
      offset += 32_767
    end
    chunks
  end

  # -- element framing -----------------------------------------------------

  def element(element_class, identifier, payload)
    if payload.bytesize > 30
      return partitioned_element(element_class, identifier, [payload])
    end

    write_header(element_class, identifier, payload.bytesize)
    @octets << payload
    @octets << PAD if payload.bytesize.odd?
    self
  end

  def partitioned_element(element_class, identifier, partitions)
    write_header(element_class, identifier, LONG_FORM)
    partitions.each_with_index do |partition, index|
      last = index == partitions.size - 1
      word = last ? partition.bytesize : CONTINUATION | partition.bytesize
      @octets << [word].pack("n") << partition
      @octets << PAD if partition.bytesize.odd?
    end
    self
  end

  def write_header(element_class, identifier, length)
    @octets << [(element_class << 12) | (identifier << 5) | length].pack("n")
  end

  def append(octets)
    @octets << octets.b
    self
  end

  # -- delimiters ----------------------------------------------------------

  def begin_metafile(name)
    element(0, 1, encode_string(name))
  end

  def end_metafile
    element(0, 2, "")
  end

  def begin_picture(name)
    element(0, 3, encode_string(name))
    reset_picture_state
    self
  end

  def begin_picture_body
    element(0, 4, "")
  end

  def end_picture
    element(0, 5, "")
  end

  # -- metafile descriptors ------------------------------------------------

  def metafile_version(value)
    element(1, 1, encode_integer(value))
  end

  def metafile_description(value)
    element(1, 2, encode_string(value))
  end

  def vdc_type(type)
    @vdc_type = type
    element(1, 3, encode_integer(type == :integer ? 0 : 1))
  end

  def integer_precision(bits)
    element(1, 4, encode_integer(bits))
    @integer_bits = bits
    self
  end

  def real_precision(form, first, second)
    payload = [form, first, second].map { |value| encode_integer(value) }.join
    element(1, 5, payload)
    @real = [form.zero? ? :fixed : :floating, first, second]
    self
  end

  def index_precision(bits)
    element(1, 6, encode_integer(bits))
    @index_bits = bits
    self
  end

  def colour_precision(bits)
    element(1, 7, encode_integer(bits))
    @colour_bits = bits
    self
  end

  def font_list(*fonts)
    element(1, 10, fonts.map { |font| encode_string(font) }.join)
  end

  def character_coding_announcer(value)
    element(1, 12, encode_integer(value))
  end

  # -- picture descriptors -------------------------------------------------

  def scaling_mode(mode, factor)
    element(2, 1, encode_integer(mode) + encode_real(factor))
  end

  def colour_selection_mode(mode)
    @colour_mode = mode
    element(2, 2, encode_integer(mode == :indexed ? 0 : 1))
  end

  def line_width_specification_mode(mode)
    @line_width_mode = mode
    element(2, 3, encode_integer(SPEC_MODE_VALUES.fetch(mode)))
  end

  def vdc_extent(first_x, first_y, second_x, second_y)
    element(2, 6,
            encode_point(first_x, first_y) + encode_point(second_x, second_y))
  end

  # -- control -------------------------------------------------------------

  def clip_rectangle(first_x, first_y, second_x, second_y)
    element(3, 5,
            encode_point(first_x, first_y) + encode_point(second_x, second_y))
  end

  def clip_indicator(on)
    element(3, 6, encode_integer(on ? 1 : 0))
  end

  def vdc_integer_precision(bits)
    element(3, 1, encode_integer(bits))
    @vdc_integer_bits = bits
    self
  end

  def vdc_real_precision(form, first, second)
    payload = [form, first, second].map { |value| encode_integer(value) }.join
    element(3, 2, payload)
    @vdc_real = [form.zero? ? :fixed : :floating, first, second]
    self
  end

  # -- primitives ----------------------------------------------------------

  def polyline(points)
    element(4, 1, points.map { |point| encode_point(point[0], point[1]) }.join)
  end

  def polygon(points)
    element(4, 7, points.map { |point| encode_point(point[0], point[1]) }.join)
  end

  def rectangle(first_x, first_y, second_x, second_y)
    element(4, 11,
            encode_point(first_x, first_y) + encode_point(second_x, second_y))
  end

  def circle(centre_x, centre_y, radius)
    element(4, 12, encode_point(centre_x, centre_y) + encode_vdc(radius))
  end

  def ellipse(centre, first_endpoint, second_endpoint)
    element(4, 17,
            encode_point(*centre) + encode_point(*first_endpoint) +
            encode_point(*second_endpoint))
  end

  def text(position_x, position_y, characters, final: true)
    flag = encode_integer(final ? 1 : 0)
    payload = encode_point(position_x, position_y) + flag
    element(4, 4, payload + encode_string(characters))
  end

  # -- attributes ----------------------------------------------------------

  def line_type(value)
    element(5, 2, encode_index(value))
  end

  def line_width(value)
    sized_attribute(5, 3, value, @line_width_mode)
  end

  def line_colour_index(value)
    element(5, 4, encode_colour_index(value))
  end

  def line_colour(red, green, blue)
    element(5, 4, [red, green, blue].map do |value|
      encode_component(value)
    end.join)
  end

  def marker_size(value)
    sized_attribute(5, 7, value, @marker_size_mode)
  end

  def edge_width(value)
    sized_attribute(5, 28, value, @edge_width_mode)
  end

  private

  def sized_attribute(element_class, identifier, value, mode)
    payload = mode == :absolute ? encode_vdc(value) : encode_real(value)
    element(element_class, identifier, payload)
  end

  # The picture descriptor and control widths take their defaults again at
  # every BEGIN PICTURE; the metafile descriptor widths do not.
  def reset_picture_state
    @vdc_integer_bits = 16
    @vdc_real = [:fixed, 16, 16]
    @colour_mode = :indexed
    @line_width_mode = :scaled
    @marker_size_mode = :scaled
    @edge_width_mode = :scaled
  end
end
