# RbCV

Lightweight OpenCV 5 bindings for Ruby. Covers common image processing (I/O, filters, contours, drawing), not the whole of OpenCV.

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

image = RbCV.imread("in.png")
contours = image
           .cvt_color(RbCV::COLOR_BGR2GRAY)
           .gaussian_blur(5)
           .threshold(0, type: RbCV::THRESH_BINARY | RbCV::THRESH_OTSU)
           .find_contours # [[[x, y], ...], ...]

image.draw_contours(contours, [0, 0, 255], thickness: 3).imwrite("out.png")
```

Find red areas and get their position:

```ruby
mask = image.cvt_color(RbCV::COLOR_BGR2HSV)
            .in_range([0, 100, 100], [10, 255, 255])
            .morphology(RbCV::MORPH_OPEN, 3)
mask.find_contours.each do |contour|
  next if RbCV.contour_area(contour) < 100

  x, y, width, height = RbCV.bounding_rect(contour)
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

- `mat[x, y]` returns one number per channel. Coordinates are always x, then y.
- Pixels and colors are in BGR order, as in OpenCV.
- Filters return a new `Mat`. Drawing methods modify the receiver and return it; use `dup` to keep the original.
- Close videos, or use the block form of `VideoCapture.open`; an open one holds a lot of memory until GC.
- `VideoCapture` includes `Enumerable`. Use `lazy` or `each` for long videos; methods like `to_a` keep every frame in memory.
- Failures raise `RbCV::Error`, including an unreadable file in `imread`.
- I/O, filters and `find_contours` release the GVL. Do not draw on a `Mat` while another thread is processing it.
- `Mat#to_binary` and `Mat.from_binary` exchange raw pixels, for example with Numo::NArray.

See [sig/rbcv.rbs](sig/rbcv.rbs) for every method and constant.

## Development

After checking out the repo, run `bin/setup` to install dependencies. Then, run `rake test` to run the tests. You can also run `bin/console` for an interactive prompt that will allow you to experiment.

To install this gem onto your local machine, run `bundle exec rake install`. To release a new version, update the version number in `version.rb`, and then run `bundle exec rake release`, which will create a git tag for the version, push git commits and the created tag, and push the `.gem` file to [rubygems.org](https://rubygems.org).

## Contributing

Bug reports and pull requests are welcome on GitHub at https://github.com/DoiYu1025/rbcv. This project is intended to be a safe, welcoming space for collaboration, and contributors are expected to adhere to the [code of conduct](https://github.com/DoiYu1025/rbcv/blob/main/CODE_OF_CONDUCT.md).

## License

The gem is available as open source under the terms of the [MIT License](https://opensource.org/licenses/MIT).

## Code of Conduct

Everyone interacting in the RbCV project's codebases, issue trackers, chat rooms and mailing lists is expected to follow the [code of conduct](https://github.com/DoiYu1025/rbcv/blob/main/CODE_OF_CONDUCT.md).
