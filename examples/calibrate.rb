# frozen_string_literal: true

# Calibrates a camera with photos of a chessboard, and corrects the distortion of the first photo.
#
# Usage: ruby examples/calibrate.rb OUTPUT PHOTO...
#        ruby examples/calibrate.rb out.png left*.jpg
# The board has 9x6 inner corners. Use 10 or more photos from different sides.
# Images: https://raw.githubusercontent.com/opencv/opencv/5.1.0/samples/data/left01.jpg to left09.jpg,
#         and left11.jpg to left14.jpg
require "rbcv"

output, *paths = ARGV
abort "Usage: ruby #{$PROGRAM_NAME} OUTPUT PHOTO..." if paths.empty?

SIZE = [9, 6].freeze
# The corners on the board. The unit is one square.
board = Array.new(SIZE[1]) { |y| Array.new(SIZE[0]) { |x| [x, y, 0] } }.flatten(1)

photos = paths.map { |path| RbCV::Mat.imread(path, :grayscale) }
views = photos.zip(paths).filter_map do |photo, path|
  corners = photo.find_chessboard_corners(SIZE)
  puts "#{path}: #{corners ? "found" : "no chessboard"}"
  corners && photo.corner_sub_pix(corners, [11, 11], [-1, -1], [%i[count eps], 30, 0.001])
end
abort "No chessboard found" if views.empty?

result = RbCV.calibrate_camera([board] * views.size, views, photos.first.size)
puts "error: #{result.rms.round(3)} pixels", "camera matrix:"
result.camera_matrix.to_a.each { |row| puts row.map { |number| format("%10.3f", number) }.join }
puts "distortion: #{result.dist_coeffs.to_a.flatten.map { |number| number.round(4) }}"

RbCV::Mat.imread(paths.first).undistort(result.camera_matrix, result.dist_coeffs).imwrite(output)
puts "-> #{output}"
