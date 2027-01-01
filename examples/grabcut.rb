# frozen_string_literal: true

# Cuts out what is in a rectangle, and makes the rest white.
#
# Usage: ruby examples/grabcut.rb INPUT OUTPUT X Y WIDTH HEIGHT
#        ruby examples/grabcut.rb messi5.jpg out.png 50 50 450 290
# Image: https://raw.githubusercontent.com/opencv/opencv/5.1.0/samples/data/messi5.jpg
require "rbcv"

input, output, *rect = ARGV
abort "Usage: ruby #{$PROGRAM_NAME} INPUT OUTPUT X Y WIDTH HEIGHT" unless rect.size == 4

image = RbCV::Mat.imread(input)
mask = image.grab_cut(rect: rect.map { |number| Integer(number) }, iter_count: 5, mode: :init_with_rect).mask
# The mask has GC_BGD (0), GC_FGD (1), GC_PR_BGD (2) and GC_PR_FGD (3): the foreground is odd.
background = mask.bitwise_and(1).compare(0, :eq)

image.fill(255, mask: background).imwrite(output)
puts "#{100 - (100 * background.count_non_zero / (image.rows * image.cols))}% is foreground -> #{output}"
