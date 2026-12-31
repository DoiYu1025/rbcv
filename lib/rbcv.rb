# frozen_string_literal: true

require_relative "rbcv/version"
require "rbcv/rbcv"

module RbCV
  # Reads frames from a video file, a URL or a camera.
  class VideoCapture
    include Enumerable

    # Like File.open: with a block, closes the video afterwards.
    def self.open(source)
      video = new(source)
      return video unless block_given?

      begin
        yield video
      ensure
        video.close
      end
    end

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
end
