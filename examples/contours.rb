# frozen_string_literal: true

# Usage: ruby examples/contours.rb INPUT OUTPUT
# Outlines every bright shape in INPUT.
require "rbcv"

input, output = ARGV
abort "Usage: ruby #{$PROGRAM_NAME} INPUT OUTPUT" unless output

image = RbCV::Mat.imread(input)
gray = image.cvt_color(RbCV::COLOR_BGR2GRAY).gaussian_blur([5, 5], 0)
binary = gray.threshold(0, 255, RbCV::THRESH_BINARY | RbCV::THRESH_OTSU).image
contours = binary.find_contours(RbCV::RETR_EXTERNAL, RbCV::CHAIN_APPROX_SIMPLE).contours

image
  .draw_contours(contours, -1, [0, 0, 255], thickness: 3)
  .put_text("#{contours.size} shapes", [10, 30], RbCV::FONT_HERSHEY_SIMPLEX, 1, [0, 255, 0])
  .imwrite(output)
puts "#{contours.size} shapes -> #{output}"
