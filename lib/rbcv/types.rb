# frozen_string_literal: true

# The extension uses these classes, and adds methods to some of them.
module RbCV
  # For values that only have numbers. Where OpenCV takes one of them, an Array of the numbers works too.
  module Numbers
    def to_a = to_h.values
    alias deconstruct to_a

    # Rounds every number to an Integer, as drawing needs.
    def round = self.class.new(*to_a.map(&:round))
  end
  private_constant :Numbers

  # A point in an image. OpenCV gives the coordinates of pixels as Integers, and exact ones as Floats.
  Point = Data.define(:x, :y) { include Numbers }
  # A point in space.
  Point3 = Data.define(:x, :y, :z) { include Numbers }
  Size = Data.define(:width, :height) { include Numbers }
  # x and y are the left side and the top.
  Rect = Data.define(:x, :y, :width, :height) { include Numbers }

  # A line between two Points. Mat#line takes them: image.line(*segment.round, color)
  LineSegment = Data.define(:pt1, :pt2) do
    def initialize(pt1:, pt2:)
      pt1 = Point.new(*pt1) if pt1.is_a?(Array)
      pt2 = Point.new(*pt2) if pt2.is_a?(Array)
      super
    end

    def to_a = [pt1, pt2]
    alias_method :deconstruct, :to_a

    def round = self.class.new(pt1.round, pt2.round)
  end

  # Touching pixels that Mat#connected_components_with_stats finds: a Rect, the number of pixels and a Point.
  ConnectedComponent = Data.define(:rect, :area, :centroid)

  # When an algorithm stops. type is TERM_CRITERIA_COUNT, TERM_CRITERIA_EPS or both.
  TermCriteria = Data.define(:type, :max_count, :epsilon) do
    def to_a = to_h.values
    alias_method :deconstruct, :to_a
  end

  # A rotated rectangle: center is a Point, size is a Size and angle is in degrees, clockwise.
  RotatedRect = Data.define(:center, :size, :angle) do
    def initialize(center:, size:, angle:)
      center = Point.new(*center) if center.is_a?(Array)
      size = Size.new(*size) if size.is_a?(Array)
      super
    end
  end

  # A point that Feature2D#detect finds: pt is a Point, size is its diameter and angle is in degrees, or -1.
  KeyPoint = Data.define(:pt, :size, :angle, :response, :octave, :class_id) do
    def initialize(pt:, size:, angle: -1, response: 0, octave: 0, class_id: -1)
      pt = Point.new(*pt) if pt.is_a?(Array)
      super
    end
  end

  # Two similar descriptors, as found by DescriptorMatcher: their positions, and the distance between them.
  DMatch = Data.define(:query_idx, :train_idx, :img_idx, :distance)

  # A face that FaceDetectorYN#detect finds: a Rect, five Points and a score from 0 to 1.
  # The right eye is that of the person, on the left of the picture.
  DetectedFace = Data.define(:rect, :right_eye, :left_eye, :nose, :right_mouth, :left_mouth, :score) do
    def landmarks = [right_eye, left_eye, nose, right_mouth, left_mouth]

    # The 15 numbers of OpenCV.
    def to_a = [*rect, *landmarks.flat_map(&:to_a), score]
  end
end
