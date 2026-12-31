# frozen_string_literal: true

# Usage: ruby examples/contours.rb INPUT OUTPUT
# Outlines every bright shape in INPUT.
require "rbcv"

input, output = ARGV
abort "Usage: ruby #{$PROGRAM_NAME} INPUT OUTPUT" unless output

image = RbCV::Mat.imread(input)
contours = image
           .cvt_color(RbCV::COLOR_BGR2GRAY)
           .gaussian_blur(5)
           .threshold(0, type: RbCV::THRESH_BINARY | RbCV::THRESH_OTSU)
           .find_contours

image
  .draw_contours(contours, [0, 0, 255], thickness: 3)
  .put_text("#{contours.size} shapes", [10, 30], [0, 255, 0])
  .imwrite(output)
puts "#{contours.size} shapes -> #{output}"
