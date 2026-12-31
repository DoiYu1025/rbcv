# frozen_string_literal: true

module RbCV
  # A rotated rectangle: center is [x, y], size is [width, height] and angle is in degrees, clockwise.
  # The extension adds methods to it.
  RotatedRect = Data.define(:center, :size, :angle)

  # A point that Feature2D#detect finds: pt is [x, y], size is its diameter and angle is in degrees, or -1.
  KeyPoint = Data.define(:pt, :size, :angle, :response, :octave, :class_id) do
    def initialize(pt:, size:, angle: -1, response: 0, octave: 0, class_id: -1) = super
  end

  # Two similar descriptors, as found by DescriptorMatcher: their positions, and the distance between them.
  DMatch = Data.define(:query_idx, :train_idx, :img_idx, :distance)
end
