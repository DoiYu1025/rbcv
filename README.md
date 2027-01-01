# RbCV

OpenCV 5 bindings for Ruby. Covers all main modules of OpenCV: image processing, video, features, neural networks (dnn), detection of QR codes, markers and faces (objdetect), calibration, stereo, motion and tracking, photo, point clouds and stitching. The modules of [opencv_contrib](https://github.com/opencv/opencv_contrib), such as ml, face, ximgproc and tracking, are covered too if your OpenCV has them.

## Installation

RbCV needs Ruby 3.3 or later, a C++17 compiler and OpenCV 5.1 or later. OpenCV 4 and 5.0 are not supported. Installing the gem compiles it, which takes a few minutes.

### macOS

```bash
brew install opencv
```

### Linux

Packages of distributions, such as Ubuntu's `libopencv-dev`, are still OpenCV 4, so build it from source. On Ubuntu or Debian, install what the build needs:

```bash
sudo apt install build-essential cmake curl git pkg-config ruby-dev \
  libavcodec-dev libavformat-dev libavutil-dev libswscale-dev \
  libjpeg-dev libpng-dev libtiff-dev libwebp-dev
```

Leave out `ruby-dev` if your Ruby comes from rbenv, mise or another version manager. Ruby 3.3 is in Ubuntu 26.04; Ubuntu 24.04 has an older one. Without the FFmpeg packages (`libav*` and `libswscale-dev`), only Motion JPEG `.avi` files can be read and written. Without the image packages, OpenCV uses its own copies of these libraries.

Then build OpenCV:

```bash
git clone https://github.com/DoiYu1025/rbcv
rbcv/bin/build-opencv ~/.local/opencv5
export PKG_CONFIG_PATH="$HOME/.local/opencv5/lib/pkgconfig"
```

`JOBS` sets the number of parallel jobs (default 4). The build takes about 15 minutes with 4 jobs, and the result about 130 MB. `PKG_CONFIG_PATH` is only needed while the gem is installed, not to use it.

### The gem

The gem is not on RubyGems.org yet. Install it from git:

```ruby
gem "rbcv", git: "https://github.com/DoiYu1025/rbcv"
```

### opencv_contrib

The gem looks for the modules of opencv_contrib when it is installed, and works without them. Homebrew's OpenCV and `bin/build-opencv` include them. `RbCV::CONTRIB_MODULES` lists what was found; the methods and classes of other modules do not exist. After changing OpenCV, install the gem again. `gem install rbcv -- --without-contrib` leaves all of them out.

RbCV follows OpenCV on patents and licenses: what OpenCV builds by default is included. Being part of OpenCV does not mean that nobody has a patent on an algorithm. The module surface_matching (`PPFMatch3D`), for example, [names patents](https://github.com/opencv/opencv_contrib/blob/master/modules/surface_matching/PATENTS.txt). It is up to you to check that you may use what you use. [docs/full-api-plan.md](https://github.com/DoiYu1025/rbcv/blob/main/docs/full-api-plan.md) lists the cases that we know of (in Japanese).

OpenCV keeps some methods behind its option `OPENCV_ENABLE_NONFREE`, because they are known to be patented or have other restrictions. They are SURF, BM3D denoising, `TonemapDurand` and KinectFusion (`Kinfu`, `ColoredKinfu` and `LargeKinfu`). RbCV has them, but they raise `RbCV::Error` unless OpenCV was built with the option:

```bash
OPENCV_ENABLE_NONFREE=ON bin/build-opencv ~/.local/opencv5-nonfree
```

`RbCV::NONFREE` tells whether it is on. Homebrew's OpenCV is built with the option on. Before using these methods or turning the option on, check that you may use them for your purpose and in your country. The license of RbCV gives no rights to them.

## Usage

```ruby
require "rbcv"

image = RbCV::Mat.imread("in.png")
gray = image.cvt_color(:bgr2gray).gaussian_blur([5, 5], 0)
binary = gray.threshold(0, 255, [:binary, :otsu]).image
contours = binary.find_contours(:external, :approx_simple).contours

image.draw_contours(contours, -1, [0, 0, 255], thickness: 3).imwrite("out.png")
```

Symbols such as `:bgr2gray` stand for the constants of OpenCV, here `RbCV::COLOR_BGR2GRAY`, which work too. [The list of symbols](https://github.com/DoiYu1025/rbcv/blob/main/docs/symbols.md) has all of them.

Find red areas and get their position:

```ruby
kernel = RbCV::Mat.structuring_element(:rect, [3, 3])
mask = image.cvt_color(:bgr2hsv)
            .in_range([0, 100, 100], [10, 255, 255])
            .morphology_ex(:open, kernel)
contours = mask.find_contours(:external, :approx_simple).contours
contours.each do |contour|
  next if contour.area < 100

  rect = contour.bounding_rect
  image.crop(rect).imwrite("#{rect.x}_#{rect.y}.png")
end
```

Find circles and lines, and draw them:

```ruby
gray = image.cvt_color(:bgr2gray).gaussian_blur([5, 5], 0)
gray.hough_circles(:gradient, 1, 20, param2: 30).each do |circle|
  image.circle(circle.center.round, circle.radius.round, [0, 255, 0], thickness: 2)
end
gray.canny(50, 150).hough_lines_p(1, Math::PI / 180, 50, min_line_length: 50).each do |line|
  image.line(line.pt1, line.pt2, [0, 0, 255], thickness: 2)
end
```

Read a video. The source is a file, a URL or a camera number:

```ruby
RbCV::VideoCapture.open("in.mp4") do |video|
  puts "#{video.width}x#{video.height}, #{video.fps} fps"
  video.each_with_index { |frame, i| frame.imwrite("frame_#{i}.png") if (i % 30).zero? }
end
```

Write a video:

```ruby
codec = RbCV::VideoWriter.fourcc(*"mp4v".chars)
RbCV::VideoWriter.open("out.mp4", codec, 30, [640, 480]) do |video|
  60.times { |i| video << RbCV::Mat.new(480, 640, :cv_8uc3).circle([i * 10, 240], 20, [0, 0, 255], :filled) }
end
```

Find the same points in two images:

```ruby
orb = RbCV::ORB.new(nfeatures: 1000)
first = orb.detect_and_compute(image1, nil)
second = orb.detect_and_compute(image2, nil)
matches = RbCV::BFMatcher.new(:hamming, true).match(first.descriptors, second.descriptors).min_by(50, &:distance)

RbCV::Mat.draw_matches(image1, first.keypoints, image2, second.keypoints, matches).imwrite("matches.png")
```

Stitch photos, or write an animation:

```ruby
panorama = RbCV::Stitcher.new.stitch([left, right])

RbCV::Animation.new(frames: frames, durations: [100] * frames.size).imwrite("out.gif")
```

React to a trackbar in a window:

```ruby
RbCV.named_window("edges")
RbCV.create_trackbar("threshold", "edges", 50, 255) { |value| gray.canny(value, value * 2).imshow("edges") }
RbCV.wait_key
```

Run a neural network, here a classifier in an ONNX file:

```ruby
model = RbCV::DNN::ClassificationModel.new("classifier.onnx")
model.set_input_params(1 / 255.0, [224, 224], [0, 0, 0], true)
best = model.classify(image)
puts "class #{best.class_id}: #{best.confidence}"
```

Find faces, with the model [YuNet](https://github.com/opencv/opencv_zoo/tree/main/models/face_detection_yunet) of OpenCV:

```ruby
detector = RbCV::FaceDetectorYN.new("face_detection_yunet_2023mar.onnx", "", image.size)
detector.detect(image).each do |face|
  image.rectangle(face.rect, [0, 255, 0], 2)
  image.circle(face.nose.round, 3, [0, 0, 255])
end
```

Learn from examples, with the module ml of opencv_contrib:

```ruby
samples = RbCV::Mat.from_array([[1, 1], [2, 1], [8, 9], [9, 8]], :cv_32fc1)
labels = RbCV::Mat.from_array([[0], [0], [1], [1]], :cv_32sc1)
svm = RbCV::ML::SVM.new
svm.train(samples, :row_sample, labels)
svm.predict(RbCV::Mat.from_array([[7, 7]], :cv_32fc1)).results.to_a # => [[1.0]]
```

Read a QR code:

```ruby
code = RbCV::QRCodeDetector.new.detect_and_decode(image)
puts code.text unless code.text.empty?
```

### From OpenCV to Ruby

[OpenCV's documentation](https://docs.opencv.org/5.x/) applies, with these differences:

| OpenCV | RbCV |
|---|---|
| `cv::GaussianBlur(src, dst, Size(5, 5), 0)` | `src.gaussian_blur([5, 5], 0)` |
| `cv::contourArea(contour)` | `contour.area` (`mat.contour_area` for points in a `Mat`) |
| `cv::merge(channels, dst)` | `RbCV::Mat.merge(channels)` |
| `src.convertTo(dst, CV_32F, 1 / 255.0)` | `src.convert_to(:cv_32fc1, 1 / 255.0)` (the channels stay as they are) |
| `cv::getTickCount()`, `cv::setNumThreads(4)` | `RbCV.tick_count`, `RbCV.num_threads = 4` |
| `cv::createCLAHE(2.0)`, `cv::ORB::create(1000)` | `RbCV::CLAHE.new(2.0)`, `RbCV::ORB.new(1000)` |
| `clahe->getClipLimit()`, `clahe->setClipLimit(3)` | `clahe.clip_limit`, `clahe.clip_limit = 3` |
| `net.getLayer(1)`, `net.setInput(blob, "x")` | `net.layer(1)`, `net.set_input(blob, "x")` (`get` goes, except in `get_affine_transform` and `get_perspective_transform`) |
| `cv::minMaxLoc(src, &min, &max, &minLoc, &maxLoc)` | `src.min_max_loc.max_loc` |
| `writer.isOpened()`, `writer.release()` | `writer.open?`, `writer.close` |
| `cv::ximgproc::thinning(src, dst)`, `cv::ml::SVM::create()` | `src.thinning`, `RbCV::ML::SVM.new` |
| `cv::ocl::useOpenCL()`, `cv::fisheye::undistortImage(...)` | `RbCV::OCL.use_opencl?`, `mat.fisheye_undistort_image(...)` |

- Arguments are in OpenCV's order, without the outputs. All can also be given as keywords: `gaussian_blur([5, 5], 0, border_type: :wrap)`.
- A constant can be a symbol: its name in lower case, without the part that the whole group has in common. An `Array` combines flags: `[:binary, :otsu]`.
- Several results come as one object, whose members have the names of the outputs: `mat.find_contours(...)` has `contours` and `hierarchy`.
- Detectors that find several things return an `Array` with one object for each.
- Points, sizes and rectangles are `RbCV::Point`, `Size` and `Rect` objects. As arguments, arrays such as `[x, y]` work too, and `[[x, y], ...]` for a list of points.
- `image[x, y]` has x first, `image.crop` makes a copy, and `Mat` has no operators such as `+`.

[Coming from OpenCV](https://github.com/DoiYu1025/rbcv/blob/main/docs/from-opencv.md) ([日本語](https://github.com/DoiYu1025/rbcv/blob/main/docs/from-opencv.ja.md)) explains the differences, also for users of Python. To look up a function by its name in OpenCV, see the tables for [the main modules](https://github.com/DoiYu1025/rbcv/blob/main/docs/opencv-names.md) and [opencv_contrib](https://github.com/DoiYu1025/rbcv/blob/main/docs/opencv-names-contrib.md).

The names of all arguments are in the documentation of the gem: `ri RbCV::Mat#gaussian_blur`, or the completion of irb. Ruby itself cannot show them, because the methods are written in C++.

### Notes

- `mat[x, y]` returns one number per channel. Coordinates are always x, then y.
- Pixels and colors are in BGR order, as in OpenCV.
- Filters return a new `Mat`. Methods that OpenCV documents as modifying an argument, such as drawing, modify it here too; drawing returns the receiver. Use `dup` to keep the original.
- Close videos, or use the block form of `open`; an open `VideoCapture` holds a lot of memory until GC, and a video is not complete until its `VideoWriter` is closed. `FileStorage` works the same way.
- `VideoCapture` includes `Enumerable`. Use `lazy` or `each` for long videos; methods like `to_a` keep every frame in memory.
- Failures raise `RbCV::Error`, including an unreadable file in `imread`. Detectors that find nothing return `nil` or empty results.
- Windows (`imshow` and others) need an OpenCV with a GUI, such as Homebrew's. The one from `bin/build-opencv` has none, and they raise `RbCV::Error`.
- Methods that do not modify a `Mat` release the GVL. Do not draw on a `Mat` while another thread is processing it.
- `VideoCapture.new(io, :ffmpeg, [])` reads a video from an `IO` or `StringIO`.
- An error in a block for a trackbar or the mouse is raised by the method that called it, such as `RbCV.wait_key`.
- Other objects, such as `ORB` and `VideoCapture`, raise `RbCV::Error` when two threads use one at the same time. Make one for each thread.
- `Mat#to_binary` and `Mat.from_binary` exchange raw pixels, for example with Numo::NArray.

### Security

RbCV passes data to OpenCV, which is written in C++. RbCV rejects arguments and files that are known to make OpenCV crash, but it cannot find everything.

- **Take models and indexes only from sources you trust.** Files for `DNN`, `FLANN::Index#load`, `ANNIndex#load`, `Face::Facemark` and `XImgProc::StructuredEdgeDetection` contain numbers that OpenCV uses as positions in memory. RbCV checks the models of `ML`, `Face::FaceRecognizer` and `CascadeClassifier`, and matrices in `FileStorage`, but not those.
- **Do not pass strings from users to `VideoCapture.new` or `open`.** It takes more than paths: FFmpeg also opens URLs and playlists, and GStreamer runs pipelines. Pass an `IO`, or check the path first. A video itself can also name other files; set the environment variable `OPENCV_FFMPEG_CAPTURE_OPTIONS` to `protocol_whitelist;file` to allow only local ones.
- **Limit the size of images from users.** A small file can become a very large image. OpenCV stops at 2^30 pixels, which is 3 GB; lower that with the environment variable `OPENCV_IO_MAX_IMAGE_PIXELS`.
- Update OpenCV and the libraries it reads images and videos with, such as libpng and FFmpeg. If you need to process files from strangers, do it in a process with few permissions.
- Report a vulnerability in private, as [SECURITY.md](https://github.com/DoiYu1025/rbcv/blob/main/SECURITY.md) says.

See [sig/generated.rbs](https://github.com/DoiYu1025/rbcv/blob/main/sig/generated.rbs) and [sig/rbcv.rbs](https://github.com/DoiYu1025/rbcv/blob/main/sig/rbcv.rbs) for every method and constant.

## Examples

[examples/](https://github.com/DoiYu1025/rbcv/tree/main/examples) has programs for common tasks, such as finding an object in a photo, cutting out the foreground, following motion in a video and calibrating a camera. They come with links to images to try them with.

## Development

After checking out the repo, run `bin/setup` to install dependencies. Then, run `rake test` to run the tests. You can also run `bin/console` for an interactive prompt that will allow you to experiment.

To install this gem onto your local machine, run `bundle exec rake install`. `bin/check-gem` installs it into an empty directory and tries it there. [docs/releasing.md](https://github.com/DoiYu1025/rbcv/blob/main/docs/releasing.md) explains how to release a new version (in Japanese).

## Contributing

Bug reports and pull requests are welcome on GitHub at https://github.com/DoiYu1025/rbcv. This project is intended to be a safe, welcoming space for collaboration, and contributors are expected to adhere to the [code of conduct](https://github.com/DoiYu1025/rbcv/blob/main/CODE_OF_CONDUCT.md).

## License

The gem is available as open source under the terms of the [MIT License](https://opensource.org/licenses/MIT).

## Code of Conduct

Everyone interacting in the RbCV project's codebases, issue trackers, chat rooms and mailing lists is expected to follow the [code of conduct](https://github.com/DoiYu1025/rbcv/blob/main/CODE_OF_CONDUCT.md).
