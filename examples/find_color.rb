# frozen_string_literal: true

# Finds red things by their hue, and draws a box around each.
#
# Usage: ruby examples/find_color.rb INPUT OUTPUT
# Image: https://raw.githubusercontent.com/opencv/opencv/5.1.0/samples/data/smarties.png
require "rbcv"

input, output = ARGV
abort "Usage: ruby #{$PROGRAM_NAME} INPUT OUTPUT" unless output

image = RbCV::Mat.imread(input)
hsv = image.cvt_color(:bgr2hsv)
# The hue goes from 0 to 179, and red is at both ends.
mask = hsv.in_range([0, 120, 80], [8, 255, 255]).bitwise_or(hsv.in_range([172, 120, 80], [179, 255, 255]))
mask = mask.morphology_ex(:open, RbCV::Mat.structuring_element(:ellipse, [5, 5]))

found = mask.find_contours(:external, :approx_simple).contours.select { |contour| contour.area > 100 }
found.each { |contour| image.rectangle(contour.bounding_rect, [0, 255, 0], 2) }
image.imwrite(output)
puts "#{found.size} red things -> #{output}"
