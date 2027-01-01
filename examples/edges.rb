# frozen_string_literal: true

# Finds edges with Canny, and colors them as in the image.
#
# Usage: ruby examples/edges.rb INPUT OUTPUT [THRESHOLD]
# Image: https://raw.githubusercontent.com/opencv/opencv/5.1.0/samples/data/fruits.jpg
require "rbcv"

input, output, threshold = ARGV
abort "Usage: ruby #{$PROGRAM_NAME} INPUT OUTPUT [THRESHOLD]" unless output

low = Float(threshold || 50)
image = RbCV::Mat.imread(input)
edges = image.cvt_color(:bgr2gray).blur([3, 3]).canny(low, low * 3)

image.fill(0, mask: edges.compare(0, :eq)).imwrite(output)
puts "#{edges.count_non_zero} pixels on edges -> #{output}"
