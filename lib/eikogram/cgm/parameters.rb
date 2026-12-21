# frozen_string_literal: true

module Eikogram
  module Cgm
    # The typed parameter structures that the decoder produces. Every known
    # element decodes its parameter list into one of these structures; an
    # element that is not in the inventory keeps its parameter octets in
    # +Raw+.
    module Parameters
      # An element without parameters, such as END PICTURE.
      Empty = Data.define

      # Undecoded parameter octets, retained so that the element can still be
      # serialized back without loss.
      Raw = Data.define(:octets)

      IntegerValue = Data.define(:value)
      RealValue = Data.define(:value)
      Index = Data.define(:value)
      Vdc = Data.define(:value)
      Enumerated = Data.define(:value, :meaning)
      Version = Data.define(:version)
      VdcType = Data.define(:vdc_type)
      Precision = Data.define(:bits)
      RealPrecision = Data.define(:precision)
      CharacterString = Data.define(:value)
      CodingAnnouncer = Data.define(:announcer)
      FontList = Data.define(:fonts)
      Point = Data.define(:x, :y)
      PointList = Data.define(:points)
      Extent = Data.define(:first_corner, :second_corner)
      Circle = Data.define(:centre, :radius)
      Ellipse = Data.define(:centre, :conjugate_diameter_endpoints)
      Size = Data.define(:value, :mode)
      Colour = Data.define(:mode, :value)
      ScalingMode = Data.define(:mode, :scale_factor)
      Text = Data.define(:position, :final_flag, :characters)
      RestrictedText = Data.define(:delta_width, :delta_height, :position,
                                   :final_flag, :characters)
    end
  end
end
