# frozen_string_literal: true

# Follows corners through a video, and draws the way that they took.
#
# Usage: ruby examples/optical_flow.rb INPUT OUTPUT
# Video: https://raw.githubusercontent.com/opencv/opencv/5.1.0/samples/data/vtest.avi
require "rbcv"

input, output = ARGV
abort "Usage: ruby #{$PROGRAM_NAME} INPUT OUTPUT" unless output

frames = RbCV::VideoCapture.open(input) { |video| video.first(100) }
grays = frames.map { |frame| frame.cvt_color(:bgr2gray) }
tracks = grays.first.good_features_to_track(100, 0.3, 7).points.map { |point| [point] }

grays.each_cons(2) do |before, after|
  break if tracks.empty?

  found = before.calc_optical_flow_pyr_lk(after, tracks.map(&:last), win_size: [15, 15])
  # The status is 0 for points that are lost.
  tracks = tracks.zip(found.next_pts.points, found.status.to_a.flatten)
                 .filter_map { |track, point, status| [*track, point] if status == 1 }
end

image = frames.last
tracks.each_with_index do |track, i|
  color = [(i * 47) % 256, (i * 101) % 256, 255 - ((i * 73) % 256)]
  image.polylines([track.map(&:round)], false, color, 2).circle(track.last.round, 4, color, :filled)
end
image.imwrite(output)
puts "#{tracks.size} points followed through #{frames.size} frames -> #{output}"
