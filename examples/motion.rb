# frozen_string_literal: true

# Marks what moves in the video of a camera that stands still.
#
# Usage: ruby examples/motion.rb INPUT OUTPUT.avi
# Video: https://raw.githubusercontent.com/opencv/opencv/5.1.0/samples/data/vtest.avi
require "rbcv"

input, output = ARGV
abort "Usage: ruby #{$PROGRAM_NAME} INPUT OUTPUT.avi" unless output

background = RbCV::BackgroundSubtractorMOG2.new
kernel = RbCV::Mat.structuring_element(:ellipse, [5, 5])
codec = RbCV::VideoWriter.fourcc(*"MJPG".chars)
most = 0
RbCV::VideoCapture.open(input) do |video|
  RbCV::VideoWriter.open(output, codec, video.fps, [video.width, video.height]) do |writer|
    video.each do |frame|
      # Shadows are 127, and what moves is 255.
      moving = background.apply(frame).threshold(200, 255, :binary).image.morphology_ex(:open, kernel).dilate(kernel)
      found = moving.find_contours(:external, :approx_simple).contours.select { |contour| contour.area > 300 }
      most = [most, found.size].max
      found.each { |contour| frame.rectangle(contour.bounding_rect, [0, 255, 0], 2) }
      writer << frame
    end
  end
end
puts "at most #{most} moving things in one frame -> #{output}"
