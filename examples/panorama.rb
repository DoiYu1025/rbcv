# frozen_string_literal: true

# Joins photos that overlap into one panorama.
#
# Usage: ruby examples/panorama.rb OUTPUT PHOTO PHOTO...
# Images: https://raw.githubusercontent.com/opencv/opencv_extra/5.x/testdata/stitching/boat1.jpg to boat6.jpg
require "rbcv"

output, *paths = ARGV
abort "Usage: ruby #{$PROGRAM_NAME} OUTPUT PHOTO PHOTO..." if paths.size < 2

begin
  panorama = RbCV::Stitcher.new.stitch(paths.map { |path| RbCV::Mat.imread(path) })
rescue RbCV::Error => e
  abort "The photos do not fit together: #{e.message}"
end
panorama.imwrite(output)
puts "#{panorama.width}x#{panorama.height} -> #{output}"
