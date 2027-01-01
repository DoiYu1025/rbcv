# frozen_string_literal: true

# Draws how often each brightness of blue, green and red is in an image.
#
# Usage: ruby examples/histogram.rb INPUT OUTPUT
# Image: https://raw.githubusercontent.com/opencv/opencv/5.1.0/samples/data/fruits.jpg
require "rbcv"

input, output = ARGV
abort "Usage: ruby #{$PROGRAM_NAME} INPUT OUTPUT" unless output

image = RbCV::Mat.imread(input)
histograms = Array.new(3) { |channel| RbCV::Mat.calc_hist([image], [channel], nil, [256], [0, 256]).to_a.flatten }
highest = histograms.flatten.max

plot = RbCV::Mat.new(300, 512, :cv_8uc3, color: 255)
histograms.zip([[255, 0, 0], [0, 200, 0], [0, 0, 255]]) do |counts, color|
  curve = counts.each_with_index.map { |count, brightness| [brightness * 2, 299 - (count / highest * 290).round] }
  plot.polylines([curve], false, color, 2, :line_aa)
end
plot.imwrite(output)
puts "average color (blue, green, red): #{image.mean.map(&:round)} -> #{output}"
