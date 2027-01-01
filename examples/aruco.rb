# frozen_string_literal: true

# Finds ArUco markers, or makes one to print.
#
# Usage: ruby examples/aruco.rb INPUT OUTPUT
#        ruby examples/aruco.rb --marker ID OUTPUT
# Image: https://raw.githubusercontent.com/opencv/opencv_extra/5.x/testdata/cv/aruco/singlemarkersoriginal.jpg
require "rbcv"

dictionary = RbCV::Aruco.predefined_dictionary(:dict_6x6_250)
case ARGV
in ["--marker", id, output]
  # Detection needs the white border.
  dictionary.generate_image_marker(Integer(id), 200).copy_make_border(30, 30, 30, 30, :constant, 255).imwrite(output)
  puts "-> #{output}"
in [input, output]
  image = RbCV::Mat.imread(input)
  found = RbCV::Aruco::ArucoDetector.new(dictionary).detect_markers(image)
  found.ids.to_a.flatten.zip(found.corners) do |id, corners|
    puts "#{id}: #{corners.points.map { |point| point.round.to_a }}"
  end
  image.draw_detected_markers(found.corners, found.ids) unless found.corners.empty?
  image.imwrite(output)
  puts "#{found.corners.size} markers -> #{output}"
else
  abort "Usage: ruby #{$PROGRAM_NAME} INPUT OUTPUT\n       ruby #{$PROGRAM_NAME} --marker ID OUTPUT"
end
