# Examples

Each of these pages has a complete program, the images it reads and writes, and the same program in Python and C++.

<Cards :items="[
  { link: '/examples/find-color', image: 'red-found.png', title: 'Find things by color', text: 'Mark everything red and get its position' },
  { link: '/examples/outlines', image: 'shapes-found.png', title: 'Outline and recognize shapes', text: 'Tell shapes apart by their corners' },
  { link: '/examples/straighten-page', image: 'page-straight.png', title: 'Straighten a photo of a page', text: 'Show a sheet of paper from straight above' },
]" />

The repository has [programs for more tasks](https://github.com/Doiyun/rbcv/tree/main/examples), with links to images to try them with.

## Short examples

In these, `image` is a color image and `gray` a grayscale one.

### Find circles and lines

```ruby
gray.gaussian_blur([5, 5], 0).hough_circles(:gradient, 1, 20, param2: 30).each do |circle|
  image.circle(circle.center.round, circle.radius.round, [0, 255, 0], thickness: 2)
end
gray.canny(50, 150).hough_lines_p(1, Math::PI / 180, 50, min_line_length: 50).each do |line|
  image.line(line.pt1, line.pt2, [0, 0, 255], thickness: 2)
end
```

### Write a video

```ruby
codec = RbCV::VideoWriter.fourcc(*"mp4v".chars)
RbCV::VideoWriter.open("out.mp4", codec, 30, [640, 480]) do |video|
  60.times { |i| video << RbCV::Mat.new(480, 640, :cv_8uc3).circle([i * 10, 240], 20, [0, 0, 255], :filled) }
end
```

### Read a video

The source is a file, a URL or a camera number. This saves every 30th frame:

```ruby
RbCV::VideoCapture.open("out.mp4") do |video|
  puts "#{video.width}x#{video.height}, #{video.fps} fps"
  video.each_with_index { |frame, i| frame.imwrite("frame_#{i}.png") if (i % 30).zero? }
end
```

### Find the same points in two images

```ruby
orb = RbCV::ORB.new(nfeatures: 1000)
first = orb.detect_and_compute(image1, nil)
second = orb.detect_and_compute(image2, nil)
matches = RbCV::BFMatcher.new(:hamming, true).match(first.descriptors, second.descriptors).min_by(50, &:distance)

RbCV::Mat.draw_matches(image1, first.keypoints, image2, second.keypoints, matches).imwrite("matches.png")
```

### Stitch photos

```ruby
panorama = RbCV::Stitcher.new.stitch([left, right])
```

### Write an animation

```ruby
RbCV::Animation.new(frames: frames, durations: [100] * frames.size).imwrite("out.gif")
```

### Read a QR code

```ruby
code = RbCV::QRCodeDetector.new.detect_and_decode(image)
puts code.text unless code.text.empty?
```

### Classify an image with a neural network

```ruby
model = RbCV::DNN::ClassificationModel.new("classifier.onnx")
model.set_input_params(1 / 255.0, [224, 224], [0, 0, 0], true)
best = model.classify(image)
puts "class #{best.class_id}: #{best.confidence}"
```

### Find faces

This uses OpenCV's model [YuNet](https://github.com/opencv/opencv_zoo/tree/main/models/face_detection_yunet):

```ruby
detector = RbCV::FaceDetectorYN.new("face_detection_yunet_2023mar.onnx", "", image.size)
detector.detect(image).each do |face|
  image.rectangle(face.rect, [0, 255, 0], 2)
  image.circle(face.nose.round, 3, [0, 0, 255])
end
```

### Train an SVM

This needs the module ml of opencv_contrib:

```ruby
samples = RbCV::Mat.from_array([[1, 1], [2, 1], [8, 9], [9, 8]], :cv_32fc1)
labels = RbCV::Mat.from_array([[0], [0], [1], [1]], :cv_32sc1)
svm = RbCV::ML::SVM.new
svm.train(samples, :row_sample, labels)
svm.predict(RbCV::Mat.from_array([[7, 7]], :cv_32fc1)).results.to_a # => [[1.0]]
```

### Use a trackbar in a window

This needs an OpenCV with a GUI, such as Homebrew's:

```ruby
RbCV.named_window("edges")
RbCV.create_trackbar("threshold", "edges", 50, 255) { |value| gray.canny(value, value * 2).imshow("edges") }
RbCV.wait_key
```
