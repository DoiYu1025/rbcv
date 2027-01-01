# frozen_string_literal: true

# Finds faces with the neural network YuNet.
#
# Usage: ruby examples/faces.rb MODEL INPUT OUTPUT
# Model: https://github.com/opencv/opencv_zoo/tree/main/models/face_detection_yunet
#        (face_detection_yunet_2023mar.onnx)
# Image: https://raw.githubusercontent.com/opencv/opencv/5.1.0/samples/data/messi5.jpg
require "rbcv"

model, input, output = ARGV
abort "Usage: ruby #{$PROGRAM_NAME} MODEL INPUT OUTPUT" unless output

image = RbCV::Mat.imread(input)
faces = RbCV::FaceDetectorYN.new(model, "", image.size, score_threshold: 0.8).detect(image)
faces.each do |face|
  image.rectangle(face.rect, [0, 255, 0], 2)
  face.landmarks.each { |point| image.circle(point.round, 3, [0, 0, 255], :filled) }
  puts "#{face.rect.to_a}, score #{face.score.round(2)}"
end
image.imwrite(output)
puts "#{faces.size} faces -> #{output}"
