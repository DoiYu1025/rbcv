# Classes, errors and threads

In the examples, `gray` is a grayscale image.

## Making objects

```ruby
clahe = RbCV::CLAHE.new(2.0, [8, 8])
clahe.clip_limit = 3
clahe.apply(gray)

orb = RbCV::ORB.new(nfeatures: 500)
found = orb.detect_and_compute(gray, nil)
found.keypoints
found.descriptors
```

`new` has the arguments of the function that makes the object in OpenCV, such as `createCLAHE`.

Most objects cannot be copied with `dup`. Those that only hold settings can, such as `SimpleBlobDetector::Params`, and so can a `DescriptorMatcher`. `cv::DescriptorMatcher::clone(true)` is `matcher.copy(true)`.

## Videos

`VideoCapture` and `VideoWriter` are open after `new`. The block form of `open` closes them at the end of the block.

| | OpenCV in Python | RbCV |
|---|---|---|
| All frames | Repeat `read` | `VideoCapture` is `Enumerable`, so use `each` and the like |
| The next frame | `read` returns a `bool` and the frame | `read` returns the frame, or `nil` at the end |
| Properties | `get(cv.CAP_PROP_FRAME_WIDTH)` and so on | `width`, `height`, `fps` and `frame_count`. Read the others with `get`, as in OpenCV |
| Writing a frame | `writer.write(frame)` | `writer << frame` |

## FileStorage

`FileStorage` is open after `new` too, and the block form of `open` closes it.

```ruby
matrix = RbCV::Mat.new(3, 3, :cv_64fc1).set_identity
RbCV::FileStorage.open("camera.yml", :write) { |file| file.write("matrix", matrix) }
RbCV::FileStorage.open("camera.yml", :read) { |file| file["matrix"].mat }
```

`file["name"].value` reads a node as a number, a `String`, a `Mat`, an `Array` or a `Hash`, and is `nil` if there is none. `FileNode` is `Enumerable` too.

## Errors

| Error | When |
|---|---|
| `RbCV::Error` | OpenCV raised a `cv::Exception`, or something failed: a file that cannot be read or written, a video that cannot be opened, equations without a solution |
| `TypeError` | An argument has the wrong class |
| `ArgumentError` | An argument is missing or unknown, or its value would crash OpenCV |
| `IndexError` | `image[x, y]` is outside of the image |
| `FrozenError` | Drawing on a frozen `Mat` |

- `RbCV::Mat.imread` raises for a file that is missing or not an image. It does not return an empty image, as OpenCV does.
- RbCV refuses arguments that are known to make OpenCV crash, run forever or write outside its memory.

## Threads

- Methods that do not modify a `Mat` run without the GVL, so other Ruby threads continue. Do not draw on a `Mat` while another thread uses it.
- An object such as `ORB` or `VideoCapture` raises `RbCV::Error` when two threads use it at the same time. Make one for each thread.
