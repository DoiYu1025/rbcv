# RbCV

OpenCV 5 for Ruby: image processing, video, neural networks, detection of faces, QR codes and markers, calibration, and nearly everything else in OpenCV.

**[Documentation](https://doiyun.github.io/rbcv/)** ([日本語](https://doiyun.github.io/rbcv/ja/))

| Before | After |
|---|---|
| <img src="site/public/images/shapes.png" alt="Six dark shapes" width="360"> | <img src="site/public/images/shapes-found.png" alt="The same shapes, outlined and labeled with their number of corners" width="360"> |

```ruby
require "rbcv"

image = RbCV::Mat.imread("shapes.png")
mask = image.cvt_color(:bgr2gray).threshold(0, 255, [:binary_inv, :otsu]).image

mask.find_contours(:external, :approx_simple).contours.each do |contour|
  image.draw_contours([contour], -1, [60, 90, 255], thickness: 4)
  puts "area #{contour.area}, #{contour.approx_poly_dp(0.02 * contour.arc_length(true), true).size} corners"
end
image.imwrite("shapes-found.png")
```

[The whole program](https://doiyun.github.io/rbcv/examples/outlines) also draws the numbers on the image, and is there in Python and C++ too.

## Installation

RbCV needs Ruby 3.3 or later, a C++17 compiler and OpenCV 5.1 or later. On macOS:

```bash
brew install opencv
gem install rbcv
```

On Linux, build OpenCV from source first, because distributions still package OpenCV 4. [Installation](https://doiyun.github.io/rbcv/guide/installation) has the steps, and explains opencv_contrib, patents and licenses.

## Documentation

- [Getting started](https://doiyun.github.io/rbcv/guide/getting-started): your first image
- [Examples](https://doiyun.github.io/rbcv/examples/), and [programs](https://github.com/Doiyun/rbcv/tree/main/examples) to run with your own images
- [Good to know](https://doiyun.github.io/rbcv/guide/notes): colors, coordinates, memory and threads
- [Security](https://doiyun.github.io/rbcv/guide/security): read this before you process files from other people
- [Coming from OpenCV](https://github.com/Doiyun/rbcv/blob/main/docs/from-opencv.md) ([日本語](https://github.com/Doiyun/rbcv/blob/main/docs/from-opencv.ja.md)): the differences, if you know OpenCV from Python or C++
- Look up a name of OpenCV in [the main modules](https://github.com/Doiyun/rbcv/blob/main/docs/opencv-names.md) or [opencv_contrib](https://github.com/Doiyun/rbcv/blob/main/docs/opencv-names-contrib.md), or [a symbol for a constant](https://github.com/Doiyun/rbcv/blob/main/docs/symbols.md)
- `ri RbCV::Mat#gaussian_blur` shows the arguments of a method. The types are in [sig/](https://github.com/Doiyun/rbcv/tree/main/sig).

## Development

Run `bin/setup` to install the dependencies, and `bundle exec rake` to compile and test. `bin/console` starts irb with RbCV. `bin/check-gem` installs the gem into an empty directory and tries it there.

The documentation is in [site/](https://github.com/Doiyun/rbcv/tree/main/site). Run `npm ci` and `npm run dev` there to see it while you write. [docs/releasing.md](https://github.com/Doiyun/rbcv/blob/main/docs/releasing.md) explains how to release a new version (in Japanese).

## Contributing

Bug reports and pull requests are welcome on GitHub at https://github.com/Doiyun/rbcv. Please follow the [code of conduct](https://github.com/Doiyun/rbcv/blob/main/CODE_OF_CONDUCT.md). Report vulnerabilities in private, as described in [SECURITY.md](https://github.com/Doiyun/rbcv/blob/main/SECURITY.md).

## License

The gem is available as open source under the terms of the [MIT License](https://opensource.org/licenses/MIT).
