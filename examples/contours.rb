# frozen_string_literal: true

# Usage: ruby examples/contours.rb INPUT OUTPUT
# Outlines every bright shape in INPUT.
require "rbcv"

input, output = ARGV
abort "Usage: ruby #{$PROGRAM_NAME} INPUT OUTPUT" unless output

image = RbCV::Mat.imread(input)
gray = image.cvt_color(:bgr2gray).gaussian_blur([5, 5], 0)
binary = gray.threshold(0, 255, %i[binary otsu]).image
contours = binary.find_contours(:external, :approx_simple).contours

image
  .draw_contours(contours, -1, [0, 0, 255], thickness: 3)
  .put_text("#{contours.size} shapes", [10, 30], :hershey_simplex, 1, [0, 255, 0])
  .imwrite(output)
puts "#{contours.size} shapes -> #{output}"
