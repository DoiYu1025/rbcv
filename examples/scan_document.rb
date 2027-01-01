# frozen_string_literal: true

# Finds a sheet of paper, or another shape with four corners, and shows it straight from above.
#
# Usage: ruby examples/scan_document.rb INPUT OUTPUT
# Image: https://raw.githubusercontent.com/opencv/opencv/5.1.0/samples/data/sudoku.png
require "rbcv"

input, output = ARGV
abort "Usage: ruby #{$PROGRAM_NAME} INPUT OUTPUT" unless output

image = RbCV::Mat.imread(input)
lines = image.cvt_color(:bgr2gray).gaussian_blur([5, 5], 0).adaptive_threshold(255, :gaussian_c, :binary_inv, 11, 2)
shapes = lines.find_contours(:external, :approx_simple).contours
              .map { |contour| contour.approx_poly_dp(0.02 * contour.arc_length(true), true) }
sheet = shapes.select { |shape| shape.size == 4 && shape.convex? }.max_by(&:area)
abort "No shape with four corners found" unless sheet

# Top left, bottom right, bottom left, top right
corners = sheet.to_a
first, *, last = corners.sort_by { |point| point.x + point.y }
left, right = (corners - [first, last]).sort_by(&:x)
distance = ->(from, to) { Math.hypot(from.x - to.x, from.y - to.y) }
width = [distance[first, right], distance[left, last]].max.round
height = [distance[first, left], distance[right, last]].max.round

matrix = RbCV::Contour.new([first, right, last, left])
                      .get_perspective_transform([[0, 0], [width, 0], [width, height], [0, height]])
image.warp_perspective(matrix, [width, height]).imwrite(output)
puts "#{width}x#{height} -> #{output}"
