# frozen_string_literal: true

require_relative "rbcv/version"
require_relative "rbcv/types" # the extension uses them
require "rbcv/rbcv"

# OpenCV 5 for Ruby. Most methods are defined by the extension.
module RbCV
  # Like Object#clone, for the classes of the extension, which define dup.
  module CloneFromDup
    def clone(freeze: nil)
      freeze = frozen? if freeze.nil?
      freeze ? dup.freeze : dup
    end
  end
  private_constant :CloneFromDup

  # An image or a matrix.
  class Mat
    include CloneFromDup

    # The points of a Mat with two or three channels or columns, as good_features_to_track and others return them.
    def points
      size = channels == 1 ? cols : channels
      klass = { 2 => Point, 3 => Point3 }[size] or raise ArgumentError, "expected two or three numbers for each point"
      to_a.flatten.each_slice(size).map { |numbers| klass.new(*numbers) }
    end
  end

  # The outline of a shape, as returned by Mat#find_contours. Its points are Integers.
  class Contour
    include CloneFromDup
    include Enumerable

    # Yields each Point.
    def each(&block)
      return to_enum { size } unless block

      to_a.each(&block)
      self
    end

    def ==(other) = other.is_a?(Contour) && to_a == other.to_a
    alias eql? ==
    def hash = to_a.hash
    def inspect = "#<#{self.class} #{to_a.map(&:to_a)}>"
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

  # A value in a file: a number, a string, a matrix, a list or a map.
  class FileNode
    include Enumerable

    # Yields the nodes of a list or a map. Those of a map have a name.
    def each(&block)
      return to_enum { size } unless block

      children.each(&block)
      self
    end
  end

  if const_defined?(:ML)
    # OpenCV crashes when it writes trees that it does not have.
    module CheckTrained
      def save(...)
        check_trained
        super
      end

      def write(...)
        check_trained
        super
      end

      private

      def check_trained
        raise Error, "the model is not trained" unless trained?
      end
    end
    private_constant :CheckTrained

    ML::DTrees.prepend CheckTrained
  end
end
