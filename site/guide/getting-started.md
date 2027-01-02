# Getting started

Install RbCV and find the edges in your first image.

## 1. Install OpenCV and the gem

You need Ruby 3.3 or later and a C++17 compiler. On macOS with Homebrew:

```sh
brew install opencv
gem install rbcv
```

On Linux, OpenCV 5 has to be built from source first. [Installation](/guide/installation) shows how.

Installing the gem compiles it, which takes a few minutes. Check that it works:

```sh
ruby -r rbcv -e 'puts RbCV.version_string'
```

This prints the version of OpenCV.

## 2. Process an image

Save [balls.png](/images/balls.png){target="_blank"}, or use a picture of your own. Put this into `edges.rb` in the same directory:

```ruby
require "rbcv"

image = RbCV::Mat.imread("balls.png")
gray = image.cvt_color(:bgr2gray)
edges = gray.gaussian_blur([5, 5], 0).canny(50, 150)
edges.imwrite("edges.png")
```

Run it:

```sh
ruby edges.rb
```

<Figures :items="[
  ['balls.png', 'balls.png'],
  ['edges.png', 'edges.png'],
]" />

## What the program does

- `RbCV::Mat` is an image, or any other matrix. `Mat.imread` reads one from a file.
- `cvt_color` converts colors. `:bgr2gray` is OpenCV's constant `COLOR_BGR2GRAY`, which works too.
- `cvt_color`, `gaussian_blur` and `canny` each return a new `Mat`, so you can chain them. `image` itself does not change.
- `[5, 5]` is the size of the blur, and `50` and `150` are the limits of `canny`. Lower limits find more edges.

## Look up a method

`ri RbCV::Mat#gaussian_blur` shows the arguments of a method, and so does the completion in irb. For what a method does, see [OpenCV's documentation](https://docs.opencv.org/5.x/).

If you know the name in OpenCV, search the tables of [the main modules](https://github.com/Doiyun/rbcv/blob/main/docs/opencv-names.md) or [opencv_contrib](https://github.com/Doiyun/rbcv/blob/main/docs/opencv-names-contrib.md).

## Next

- [Examples](/examples/): programs for common tasks, with images from before and after
- [Good to know](/guide/notes): colors, coordinates, memory and threads
- [Coming from OpenCV](https://github.com/Doiyun/rbcv/blob/main/docs/from-opencv.md): the differences, if you know OpenCV from Python or C++
