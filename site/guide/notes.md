# Good to know

## Pixels and colors

- Coordinates are always x, then y: `image[x, y]`. The result has one number for each channel.
- Colors are in the order blue, green, red, as in OpenCV. Red is `[0, 0, 255]`.
- `Mat` has no operators such as `+`. Use `add`, `subtract` and so on.
- `Mat#to_binary` and `Mat.from_binary` exchange raw pixels, for example with Numo::NArray.

## What changes an image

Filters return a new `Mat`. Methods that OpenCV documents as modifying an argument modify it here too. The most common ones are those that draw, and they return the receiver. Use `dup` to keep the original:

```ruby
image = RbCV::Mat.imread("balls.png")
marked = image.dup.circle([95, 95], 60, [0, 0, 255], thickness: 3)
```

## Errors

- Failures raise `RbCV::Error`. This includes a file that `imread` cannot read.
- Detectors that find nothing return `nil` or an empty result.
- An error in the block of a trackbar or the mouse is raised by the method that called it, such as `RbCV.wait_key`.

## Videos and files

- Close videos, or use `open` with a block. An open `VideoCapture` holds a lot of memory until the garbage collector runs, and a video is not complete until its `VideoWriter` is closed. `FileStorage` works the same way.
- `VideoCapture` includes `Enumerable`. For long videos, use `each` or `lazy`, because methods like `to_a` keep every frame in memory.
- `VideoCapture.new(io, :ffmpeg, [])` reads a video from an `IO` or `StringIO`.

## Windows

`imshow` and the other methods for windows need an OpenCV with a GUI, such as Homebrew's. The one from `bin/build-opencv` has none, and they raise `RbCV::Error`.

## Threads

- Methods that do not modify a `Mat` release the GVL, so other threads can run.
- Do not draw on a `Mat` while another thread processes it.
- Make one `ORB`, `VideoCapture` and so on for each thread. They raise `RbCV::Error` when two threads use the same object at the same time.
