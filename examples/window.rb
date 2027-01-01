# frozen_string_literal: true

# Shows an image in a window. The trackbar changes the edges, and a click prints the color.
# OpenCV needs a GUI for this: the one from Homebrew has it, and the one from bin/build-opencv does not.
#
# Usage: ruby examples/window.rb INPUT
# Image: https://raw.githubusercontent.com/opencv/opencv/5.1.0/samples/data/fruits.jpg
require "rbcv"

abort "Usage: ruby #{$PROGRAM_NAME} INPUT" if ARGV.empty?

image = RbCV::Mat.imread(ARGV.first)
gray = image.cvt_color(:bgr2gray).blur([3, 3])

begin
  RbCV.named_window("image")
rescue RbCV::Error => e
  abort "No window: OpenCV was built without a GUI, or there is no screen (#{e.message})"
end
show = ->(low) { image.dup.fill([0, 255, 0], mask: gray.canny(low, low * 3)).imshow("image") }
RbCV.create_trackbar("threshold", "image", 50, 200, &show)
RbCV.set_mouse_callback("image") do |event, x, y, _flags|
  puts "#{x}, #{y}: #{image[x, y]}" if event == RbCV::EVENT_LBUTTONDOWN
end

show[50]
puts "Press a key in the window to close it."
RbCV.wait_key
RbCV.destroy_all_windows
