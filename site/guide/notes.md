# Good to know

## Pixels and colors

- Coordinates are always x, then y: `image[x, y]`. The result has one number for each channel.
- Colors are in the order blue, green, red, as in OpenCV. Red is `[0, 0, 255]`.
- `Mat` has no operators such as `+`. Use `add`, `subtract` and so on.
- `Mat#to_binary` and `Mat.from_binary` exchange raw pixels, for example with Numo::NArray.

## Methods that change an image

Filters return a new `Mat`. Methods that OpenCV documents as modifying an argument modify it here too. The most common are the drawing methods, which return the image that they drew on. Use `dup` to keep the original:

```ruby
image = RbCV::Mat.imread("balls.png")
marked = image.dup.circle([95, 95], 60, [0, 0, 255], thickness: 3)
```

## Errors

- Failures raise `RbCV::Error`. This includes a file that `imread` cannot read.
- Detectors that find nothing return `nil` or an empty result.
- An error in the block of a trackbar or mouse callback is raised by the method that called the block, such as `RbCV.wait_key`.

## Videos and files

- Close videos, or use `open` with a block. An open `VideoCapture` holds a lot of memory until the garbage collector runs, and a video is not complete until its `VideoWriter` is closed. `FileStorage` works the same way.
- `VideoCapture` includes `Enumerable`. For long videos, use `each` or `lazy`, because methods like `to_a` keep every frame in memory.
- `VideoCapture.new(io, :ffmpeg, [])` reads a video from an `IO` or `StringIO`.

## Windows

`imshow` and the other methods for windows need an OpenCV with a GUI, such as Homebrew's. The one from `bin/build-opencv` has no GUI, so with it these methods raise `RbCV::Error`.

## Threads

- Methods that do not modify a `Mat` release the GVL, so other threads can run.
- Do not draw on a `Mat` while another thread processes it.
- Give each thread its own `ORB`, `VideoCapture` and so on. They raise `RbCV::Error` when two threads use the same object at the same time.
