# frozen_string_literal: true

# Finds an object in a photo, also if it is turned, smaller or partly hidden.
#
# Usage: ruby examples/match_images.rb OBJECT PHOTO OUTPUT
# Images: https://raw.githubusercontent.com/opencv/opencv/5.1.0/samples/data/box.png
#         https://raw.githubusercontent.com/opencv/opencv/5.1.0/samples/data/box_in_scene.png
require "rbcv"

object_path, photo_path, output = ARGV
abort "Usage: ruby #{$PROGRAM_NAME} OBJECT PHOTO OUTPUT" unless output

object, photo = [object_path, photo_path].map { |path| RbCV::Mat.imread(path) }
sift = RbCV::SIFT.new
in_object, in_photo = [object, photo].map { |image| sift.detect_and_compute(image, nil) }

# A match is good if the second best one is much worse.
pairs = RbCV::BFMatcher.new.knn_match(in_object.descriptors, in_photo.descriptors, 2)
matches = pairs.select { |best, second| second && best.distance < 0.75 * second.distance }.map(&:first)
abort "Only #{matches.size} matches: the object is not in the photo" if matches.size < 10

from = RbCV::Mat.from_points(matches.map { |match| in_object.keypoints[match.query_idx].pt })
to = matches.map { |match| in_photo.keypoints[match.train_idx].pt }
found = from.find_homography(to, :ransac, 5)

corners = RbCV::Mat.from_points([[0, 0], [object.width, 0], [object.width, object.height], [0, object.height]])
outline = corners.perspective_transform(found.matrix).points.map(&:round)
photo.polylines([outline], true, [0, 255, 0], 3)
RbCV::Mat.draw_matches(object, in_object.keypoints, photo, in_photo.keypoints, matches,
                       matches_mask: found.mask.to_a.flatten.map(&:positive?), flags: :not_draw_single_points)
         .imwrite(output)
puts "#{found.mask.count_non_zero} of #{matches.size} matches fit -> #{output}"
