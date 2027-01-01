# frozen_string_literal: true

# Outlines every dark shape on a bright background, and counts them.
#
# Usage: ruby examples/contours.rb INPUT OUTPUT
# Image: https://raw.githubusercontent.com/opencv/opencv/5.1.0/samples/data/pic1.png
require "rbcv"

input, output = ARGV
abort "Usage: ruby #{$PROGRAM_NAME} INPUT OUTPUT" unless output

image = RbCV::Mat.imread(input)
gray = image.cvt_color(:bgr2gray).gaussian_blur([5, 5], 0)
binary = gray.threshold(0, 255, %i[binary_inv otsu]).image
contours = binary.find_contours(:external, :approx_simple).contours

image
  .draw_contours(contours, -1, [0, 0, 255], thickness: 3)
  .put_text("#{contours.size} shapes", [10, 30], :hershey_simplex, 1, [0, 160, 0])
  .imwrite(output)
puts "#{contours.size} shapes -> #{output}"
