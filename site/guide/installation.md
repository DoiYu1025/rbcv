# Installation

RbCV needs:

- Ruby 3.3 or later
- A C++17 compiler
- OpenCV 5.1 or later. OpenCV 4 and 5.0 do not work.

## macOS

```sh
brew install opencv
gem install rbcv
```

## Linux

Distributions still package OpenCV 4, as Ubuntu does in `libopencv-dev`, so build OpenCV from source. These are the steps for Ubuntu and Debian.

1. Install what the build needs:

   ```sh
   sudo apt install build-essential cmake curl git pkg-config ruby-dev \
     libavcodec-dev libavformat-dev libavutil-dev libswscale-dev \
     libjpeg-dev libpng-dev libtiff-dev libwebp-dev
   ```

   Leave out `ruby-dev` if your Ruby comes from rbenv, mise or another version manager. Ubuntu 26.04 has Ruby 3.3, but the Ruby of Ubuntu 24.04 is too old.

2. Build OpenCV. This takes about 15 minutes with 4 jobs, and the result needs about 130 MB. `JOBS` sets the number of jobs.

   ```sh
   git clone https://github.com/Doiyun/rbcv
   JOBS=4 rbcv/bin/build-opencv ~/.local/opencv5
   ```

3. Install the gem. `PKG_CONFIG_PATH` tells it where OpenCV is. You only need it while you install the gem.

   ```sh
   export PKG_CONFIG_PATH="$HOME/.local/opencv5/lib/pkgconfig"
   gem install rbcv
   ```

::: details What the optional packages are for
Without the FFmpeg packages (`libav*` and `libswscale-dev`), only Motion JPEG `.avi` files can be read and written. Without the image packages, OpenCV uses its own copies of these libraries.
:::

## With Bundler

```sh
bundle add rbcv
```

On Linux, set `PKG_CONFIG_PATH` first, as in step 3.

## If it does not work

::: details "OpenCV 5 was not found by pkg-config"
The terminal does not know where OpenCV is. Set `PKG_CONFIG_PATH` as in step 3, in the same terminal. This command then prints the version:

```sh
pkg-config --modversion opencv5
```

If OpenCV is somewhere else, look for the file `opencv5.pc` and use its directory.
:::

::: details A class or method does not exist
It may belong to a module of opencv_contrib that your OpenCV does not have. `RbCV::CONTRIB_MODULES` lists the modules that were found.
:::

## opencv_contrib

The gem looks for the modules of [opencv_contrib](https://github.com/opencv/opencv_contrib) when it is installed, and works without them. Homebrew's OpenCV and `bin/build-opencv` include them. After changing OpenCV, install the gem again.

To leave all of them out:

```sh
gem install rbcv -- --without-contrib
```

## Patents and licenses

RbCV follows OpenCV: what OpenCV builds by default is included. Being part of OpenCV does not mean that nobody has a patent on an algorithm. The module surface_matching (`PPFMatch3D`), for example, [names patents](https://github.com/opencv/opencv_contrib/blob/master/modules/surface_matching/PATENTS.txt). It is up to you to check that you may use a method. We list [the cases that we know of](https://github.com/Doiyun/rbcv/blob/main/docs/full-api-plan.md) in Japanese.

OpenCV keeps some methods behind its option `OPENCV_ENABLE_NONFREE`, because they are known to be patented or have other restrictions:

- SURF
- BM3D denoising
- `TonemapDurand`
- KinectFusion (`Kinfu`, `ColoredKinfu` and `LargeKinfu`)

RbCV has them, but they raise `RbCV::Error` unless OpenCV was built with the option:

```sh
OPENCV_ENABLE_NONFREE=ON rbcv/bin/build-opencv ~/.local/opencv5-nonfree
```

`RbCV::NONFREE` tells whether the option is on. Homebrew's OpenCV has it on.

::: warning
Before you use these methods or turn the option on, check that you may use them for your purpose and in your country. The license of RbCV gives no rights to them.
:::
