# frozen_string_literal: true

# Learns to read handwritten digits, and counts how many it reads correctly.
#
# Usage: ruby examples/digits.rb digits.png
# Image: https://raw.githubusercontent.com/opencv/opencv/5.1.0/samples/data/digits.png
#        It has 50 rows with 100 digits, 20x20 pixels each: 5 rows of 0, 5 rows of 1 and so on.
require "rbcv"

abort "Usage: ruby #{$PROGRAM_NAME} digits.png" if ARGV.empty?
abort "This needs the module ml of opencv_contrib" unless RbCV::CONTRIB_MODULES.include?(:ml)

SIZE = 20
sheet = RbCV::Mat.imread(ARGV.first, :grayscale)
digits = (sheet.height / SIZE).times.flat_map do |y|
  (sheet.width / SIZE).times.map do |x|
    # All pixels of a digit in one row
    [sheet.crop(x * SIZE, y * SIZE, SIZE, SIZE).reshape([1, SIZE * SIZE]), y / 5]
  end
end

# Learn from one half, and test with the other.
learn, test = digits.partition.with_index { |_, i| i.even? }.map do |half|
  [RbCV::Mat.vconcat(half.map(&:first)).convert_to(:cv_32fc1), half.map(&:last)]
end
model = RbCV::ML::KNearest.new
model.train(learn[0], :row_sample, RbCV::Mat.from_array(learn[1].map { |digit| [digit] }, :cv_32sc1))

read = model.find_nearest(test[0], 5).results.to_a.flatten.map(&:to_i)
correct = read.zip(test[1]).count { |found, digit| found == digit }
puts "#{correct} of #{read.size} correct (#{(100.0 * correct / read.size).round(1)}%)"
