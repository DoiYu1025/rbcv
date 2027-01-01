# frozen_string_literal: true

# Shows how near things are, from two photos that were taken next to each other. Red is near, and blue is far.
#
# Usage: ruby examples/stereo_depth.rb LEFT RIGHT OUTPUT
# The photos must be rectified: a point has the same height in both.
# Images: https://raw.githubusercontent.com/opencv/opencv/5.1.0/samples/data/aloeL.jpg
#         https://raw.githubusercontent.com/opencv/opencv/5.1.0/samples/data/aloeR.jpg
require "rbcv"

left_path, right_path, output = ARGV
abort "Usage: ruby #{$PROGRAM_NAME} LEFT RIGHT OUTPUT" unless output

# Half of the size is faster, and enough.
left, right = [left_path, right_path].map { |path| RbCV::Mat.imread(path).pyr_down }
block = 5
matcher = RbCV::StereoSGBM.new(min_disparity: 0, num_disparities: 128, block_size: block,
                               p1: 8 * 3 * (block**2), p2: 32 * 3 * (block**2), disp12_max_diff: 1,
                               uniqueness_ratio: 10, speckle_window_size: 100, speckle_range: 2)
# The disparity is how far a point moved between the photos, in 1/16 of a pixel. It is negative where it is unknown.
disparity = matcher.compute(left, right)
unknown = disparity.compare(0, :lt)

colors = disparity.normalize(0, 255, :minmax, :cv_8uc1).apply_color_map(:jet)
colors.fill(0, mask: unknown).imwrite(output)
known = 100 - (100 * unknown.count_non_zero / (unknown.rows * unknown.cols))
puts "#{known}% of the pixels have a depth -> #{output}"
