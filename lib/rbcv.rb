# frozen_string_literal: true

require_relative "rbcv/version"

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

require "rbcv/rbcv"

module RbCV
  # The outline of a shape, as returned by Mat#find_contours. Its points are Integers.
  class Contour
    include Enumerable

    # Yields each point as [x, y].
    def each(&block)
      return to_enum { size } unless block

      to_a.each(&block)
      self
    end

    def ==(other) = other.is_a?(Contour) && to_a == other.to_a
  end

  # Like File.open: with a block, closes the object afterwards.
  module OpenWithBlock
    def open(...)
      object = new(...)
      return object unless block_given?

      begin
        yield object
      ensure
        object.close
      end
    end
  end
  private_constant :OpenWithBlock

  # Reads frames from a video file, a URL or a camera.
  class VideoCapture
    extend OpenWithBlock
    include Enumerable

    # Yields the remaining frames.
    def each
      return to_enum unless block_given?

      while (frame = read)
        yield frame
      end
      self
    end

    def width = get(CAP_PROP_FRAME_WIDTH).to_i
    def height = get(CAP_PROP_FRAME_HEIGHT).to_i
    def fps = get(CAP_PROP_FPS)
    # An estimate for some formats, and not positive for cameras.
    def frame_count = get(CAP_PROP_FRAME_COUNT).to_i
  end

  # Writes a video file.
  class VideoWriter
    extend OpenWithBlock
    alias << write
  end

  # Reads and writes numbers and matrices in XML, YAML and JSON files.
  class FileStorage
    extend OpenWithBlock
  end
end

# Only if OpenCV has the module ml.
if RbCV.const_defined?(:ML)
  RbCV::ML::DTrees.class_eval do
    # OpenCV crashes when it writes trees that it does not have.
    %i[save write].each do |name|
      define_method(name) do |*args, **options|
        raise RbCV::Error, "the model is not trained" unless trained?

        super(*args, **options)
      end
    end
  end
end
