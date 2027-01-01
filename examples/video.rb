# frozen_string_literal: true

# Reads a video, changes every frame and writes a new video.
#
# Usage: ruby examples/video.rb INPUT OUTPUT.avi
#        INPUT is a file or a URL.
# Video: https://raw.githubusercontent.com/opencv/opencv/5.1.0/samples/data/vtest.avi
require "rbcv"

input, output = ARGV
abort "Usage: ruby #{$PROGRAM_NAME} INPUT OUTPUT.avi" unless output

codec = RbCV::VideoWriter.fourcc(*"MJPG".chars) # works without FFmpeg, in .avi files
RbCV::VideoCapture.open(input) do |video|
  RbCV::VideoWriter.open(output, codec, video.fps, [video.width, video.height]) do |writer|
    video.each_with_index do |frame, i|
      time = format("%.1f s", i / video.fps)
      writer << frame.apply_color_map(:bone).put_text(time, [10, 30], :hershey_simplex, 1, [255, 255, 255], 2, :line_aa)
    end
  end
  puts "#{video.width}x#{video.height}, #{video.fps} frames per second -> #{output}"
end
