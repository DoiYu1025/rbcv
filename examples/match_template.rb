# frozen_string_literal: true

# Finds the place where a small image is in a large one. It must have the same size and direction there.
#
# Usage: ruby examples/match_template.rb IMAGE TEMPLATE OUTPUT
# Images: https://raw.githubusercontent.com/opencv/opencv/5.1.0/samples/data/pic1.png
#         https://raw.githubusercontent.com/opencv/opencv/5.1.0/samples/data/templ.png
require "rbcv"

input, template_path, output = ARGV
abort "Usage: ruby #{$PROGRAM_NAME} IMAGE TEMPLATE OUTPUT" unless output

image = RbCV::Mat.imread(input)
template = RbCV::Mat.imread(template_path)
best = image.match_template(template, :ccoeff_normed).min_max_loc

place = RbCV::Rect.new(*best.max_loc, *template.size)
image.rectangle(place, [0, 255, 0], 2).imwrite(output)
puts "at #{place.x}, #{place.y} with a score of #{best.max_val.round(2)} (1 is equal) -> #{output}"
