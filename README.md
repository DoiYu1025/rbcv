# RbCV

Lightweight OpenCV 5 bindings for Ruby. Covers the functions of OpenCV's core, imgproc, geometry and imgcodecs modules, and video input.

## Installation

Install OpenCV 5 first. OpenCV 4 is not supported.

macOS:

```bash
brew install opencv
```

Linux: distribution packages such as Ubuntu's `libopencv-dev` are still OpenCV 4, so build it from source. From a checkout of this repository (needs CMake, a C++17 compiler and pkg-config):

```bash
bin/build-opencv ~/.local/opencv5
export PKG_CONFIG_PATH="$HOME/.local/opencv5/lib/pkgconfig"
```

Before building, install the FFmpeg development packages. Without them only Motion JPEG `.avi` files can be read:

```bash
sudo apt install libavcodec-dev libavformat-dev libavutil-dev libswscale-dev
```

Install the JPEG, PNG, TIFF and WebP development packages as well to use the system codecs. `JOBS` sets the number of parallel jobs (default 4).

The gem is not on RubyGems.org yet. Install it from git:

```ruby
gem "rbcv", git: "https://github.com/DoiYu1025/rbcv"
```

## Usage

```ruby
require "rbcv"

image = RbCV::Mat.imread("in.png")
gray = image.cvt_color(RbCV::COLOR_BGR2GRAY).gaussian_blur([5, 5], 0)
_, binary = gray.threshold(0, 255, RbCV::THRESH_BINARY | RbCV::THRESH_OTSU)
contours, = binary.find_contours(RbCV::RETR_EXTERNAL, RbCV::CHAIN_APPROX_SIMPLE)

image.draw_contours(contours, -1, [0, 0, 255], thickness: 3).imwrite("out.png")
```

Find red areas and get their position:

```ruby
kernel = RbCV::Mat.get_structuring_element(RbCV::MORPH_RECT, [3, 3])
mask = image.cvt_color(RbCV::COLOR_BGR2HSV)
            .in_range([0, 100, 100], [10, 255, 255])
            .morphology_ex(RbCV::MORPH_OPEN, kernel)
contours, = mask.find_contours(RbCV::RETR_EXTERNAL, RbCV::CHAIN_APPROX_SIMPLE)
contours.each do |contour|
  next if contour.area < 100

  x, y, width, height = contour.bounding_rect
  image.crop(x, y, width, height).imwrite("#{x}_#{y}.png")
end
```

Read a video. The source is a file, a URL or a camera number:

```ruby
RbCV::VideoCapture.open("in.mp4") do |video|
  puts "#{video.width}x#{video.height}, #{video.fps} fps"
  video.each_with_index { |frame, i| frame.imwrite("frame_#{i}.png") if (i % 30).zero? }
end
```

### From OpenCV to Ruby

[OpenCV's documentation](https://docs.opencv.org/5.x/) applies, with these differences:

| OpenCV | RbCV |
|---|---|
| `cv::GaussianBlur(src, dst, Size(5, 5), 0)` | `src.gaussian_blur([5, 5], 0)` |
| `cv::contourArea(contour)` | `contour.area` (`mat.contour_area` for points in a `Mat`) |
| `cv::merge(channels, dst)` | `RbCV::Mat.merge(channels)` |
| `cv::getTickCount()`, `cv::setNumThreads(4)` | `RbCV.tick_count`, `RbCV.num_threads = 4` |
| `cv::ocl::useOpenCL()`, `cv::fisheye::undistortImage(...)` | `RbCV::OCL.use_opencl?`, `mat.fisheye_undistort_image(...)` |

- Arguments are in OpenCV's order, without the outputs. All can also be given as keywords: `gaussian_blur([5, 5], 0, border_type: RbCV::BORDER_WRAP)`.
- The return value and the outputs are returned together: `threshold` returns `[value, mat]`.
- Points are `[x, y]`, sizes `[width, height]`, rectangles `[x, y, width, height]`, colors `[b, g, r]` or a number, and termination criteria `[type, max_count, epsilon]`.
- Numbers and colors also work as operands: `image.add(10)`, `image.subtract([10, 0, 0])`.
- Use `Mat.from_array([[1.0, 0.0], [0.0, 1.0]], RbCV::CV_64FC1)` and `Mat#to_a` for matrices and points that are not Integers.

### Notes

- `mat[x, y]` returns one number per channel. Coordinates are always x, then y.
- Pixels and colors are in BGR order, as in OpenCV.
- Filters return a new `Mat`. Methods that OpenCV documents as modifying an argument, such as drawing, modify it here too; drawing returns the receiver. Use `dup` to keep the original.
- Close videos, or use the block form of `VideoCapture.open`; an open one holds a lot of memory until GC.
- `VideoCapture` includes `Enumerable`. Use `lazy` or `each` for long videos; methods like `to_a` keep every frame in memory.
- Failures raise `RbCV::Error`, including an unreadable file in `imread`.
- Methods that do not modify a `Mat` release the GVL. Do not draw on a `Mat` while another thread is processing it.
- `Mat#to_binary` and `Mat.from_binary` exchange raw pixels, for example with Numo::NArray.

See [sig/generated.rbs](sig/generated.rbs) and [sig/rbcv.rbs](sig/rbcv.rbs) for every method and constant.

## Development

After checking out the repo, run `bin/setup` to install dependencies. Then, run `rake test` to run the tests. You can also run `bin/console` for an interactive prompt that will allow you to experiment.

To install this gem onto your local machine, run `bundle exec rake install`. To release a new version, update the version number in `version.rb`, and then run `bundle exec rake release`, which will create a git tag for the version, push git commits and the created tag, and push the `.gem` file to [rubygems.org](https://rubygems.org).

## Contributing

Bug reports and pull requests are welcome on GitHub at https://github.com/DoiYu1025/rbcv. This project is intended to be a safe, welcoming space for collaboration, and contributors are expected to adhere to the [code of conduct](https://github.com/DoiYu1025/rbcv/blob/main/CODE_OF_CONDUCT.md).

## License

The gem is available as open source under the terms of the [MIT License](https://opensource.org/licenses/MIT).

## Code of Conduct

Everyone interacting in the RbCV project's codebases, issue trackers, chat rooms and mailing lists is expected to follow the [code of conduct](https://github.com/DoiYu1025/rbcv/blob/main/CODE_OF_CONDUCT.md).
