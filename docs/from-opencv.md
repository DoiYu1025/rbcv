# Coming from OpenCV

[日本語](from-opencv.ja.md)

RbCV has the functions of OpenCV 5, but not always in the same form. This guide is for people who know OpenCV from C++ or Python, or who follow [OpenCV's documentation](https://docs.opencv.org/5.x/) or a tutorial.

To look up a single function, search for its OpenCV name in [the main modules](opencv-names.md) or [opencv_contrib](opencv-names-contrib.md). The tables have the name in RbCV and what the method returns.

- [An example](#an-example)
- [Names](#names)
- [Arguments](#arguments)
- [Symbols for constants](#symbols-for-constants)
- [Results](#results)
- [Results that differ from OpenCV's](#results-that-differ-from-opencvs)
- [Mat](#mat)
- [Colors and numbers](#colors-and-numbers)
- [Points, sizes and rectangles](#points-sizes-and-rectangles)
- [Drawing](#drawing)
- [Classes](#classes)
- [Errors](#errors)
- [Threads](#threads)
- [What is missing](#what-is-missing)

In the examples, `image` is a BGR image and `gray` a gray one.

## An example

In Python:

```python
gray = cv.cvtColor(image, cv.COLOR_BGR2GRAY)
_, binary = cv.threshold(gray, 0, 255, cv.THRESH_OTSU)
contours, _ = cv.findContours(binary, cv.RETR_EXTERNAL, cv.CHAIN_APPROX_SIMPLE)
for contour in contours:
    if cv.contourArea(contour) > 100:
        x, y, w, h = cv.boundingRect(contour)
        cv.rectangle(image, (x, y), (x + w, y + h), (0, 0, 255), 2)
```

In Ruby:

```ruby
gray = image.cvt_color(:bgr2gray)
binary = gray.threshold(0, 255, :otsu).image
binary.find_contours(:external, :approx_simple).contours.each do |contour|
  image.rectangle(contour.bounding_rect, [0, 0, 255], thickness: 2) if contour.area > 100
end
```

## Names

Names are in snake_case, and a function is a method of the object that it works on:

| OpenCV | RbCV |
|---|---|
| The first argument is an image or a matrix: `cv::GaussianBlur(src, dst, ...)` | A method of `Mat`: `src.gaussian_blur(...)` |
| The first argument is a contour: `cv::arcLength(contour, true)` | A method of `Contour`, and also of `Mat` for points that are not Integers: `contour.arc_length(true)` |
| It makes a `Mat`, or takes several equal ones: `cv::imread(path)`, `cv::merge(channels, dst)` | A class method: `RbCV::Mat.imread(path)`, `RbCV::Mat.merge(channels)` |
| It works on nothing: `cv::getTickCount()` | A module function: `RbCV.tick_count` |
| A namespace: `cv::dnn::Net`, `cv::ml::SVM` | A module: `RbCV::DNN::Net`, `RbCV::ML::SVM` |
| A function in the namespace of a module: `cv::ximgproc::thinning(src, dst)` | Still a method of `Mat`: `src.thinning` |
| `cv::fisheye::undistortImage(...)` | With the namespace in its name: `mat.fisheye_undistort_image(...)` |
| `cv::createCLAHE(2.0)`, `cv::ORB::create(1000)` | `new`: `RbCV::CLAHE.new(2.0)`, `RbCV::ORB.new(1000)` |
| `getClipLimit()`, `setClipLimit(3)` | `clip_limit`, `clip_limit = 3` |
| `setInput(blob, "x")`, with several arguments | `set_input(blob, "x")` |
| `isContourConvex(contour)`, `ocl::useOpenCL()` | `contour.convex?`, `RbCV::OCL.use_opencl?` |
| `isOpened()`, `release()` | `open?`, `close` |
| `operator()` | `apply` |

`get` is never part of a name, with two exceptions: `get_affine_transform` and `get_perspective_transform` compute the matrix that `warp_affine` and `warp_perspective` need, and `perspective_transform` is another function.

Constants keep their names: `cv::COLOR_BGR2GRAY` is `RbCV::COLOR_BGR2GRAY`, and `cv::dnn::DNN_BACKEND_OPENCV` is `RbCV::DNN::DNN_BACKEND_OPENCV`. The values of an `enum class` get its name as a prefix: `cv::OdometryType::DEPTH` is `RbCV::ODOMETRY_TYPE_DEPTH`. `cv::TermCriteria::EPS` is `RbCV::TERM_CRITERIA_EPS`.

## Arguments

The order and the defaults are those of the C++ function, without the receiver and without the outputs. Python has other positions, because it puts optional outputs such as `dst` between the arguments.

```ruby
gray.canny(50, 150)
image.gaussian_blur([5, 5], 0)

# Every argument can be a keyword. This is the best way to skip the ones before it.
image.gaussian_blur([5, 5], 0, border_type: :reflect)
image.resize(fx: 0.5, fy: 0.5)

# nil stands for the default value, and for "no mask" or "no matrix" (cv::noArray() or None).
image.gaussian_blur([5, 5], 0, nil, :reflect)
```

| C++ | RbCV |
|---|---|
| `Point(1, 2)`, `Size(5, 5)`, `Rect(0, 0, 9, 9)` | `[1, 2]`, `[5, 5]`, `[0, 0, 9, 9]`, or `Point`, `Size` and `Rect` objects |
| `Scalar(255, 0, 0)` | `[255, 0, 0]`, or one number |
| `Range(1, 5)` | `1...5` |
| `TermCriteria(COUNT + EPS, 30, 0.01)` | `[[:count, :eps], 30, 0.01]` |
| A list of points: `std::vector<Point2f>`, `np.float32([[0, 0], ...])` | `[[0, 0], [0.5, 1]]`, an `Array` of `Point`, a `Contour` or a `Mat`. See [points](#points-sizes-and-rectangles) |
| A small matrix, as in `cv::filter2D` or for a camera | `[[0, -1, 0], [-1, 5, -1], [0, -1, 0]]`, or a `Mat` |
| `std::vector<Mat>` | An `Array` of `Mat` |
| `flann::KDTreeIndexParams(4)` | `{ algorithm: :kdtree, trees: 4 }` |
| A callback and `void* userdata` | A block |

Some functions read and write the same argument, and need it although it is often empty, such as the mask of `cv::grabCut`. With keywords, leave it out:

```ruby
image.grab_cut(rect: [20, 20, 200, 200], iter_count: 1, mode: :init_with_rect).mask
```

In irb and with `ri RbCV::Mat#grab_cut`, the documentation shows the names of the arguments.

## Symbols for constants

Where OpenCV takes one of its constants, a symbol works too. [The list](symbols.md) has the symbols for every argument.

```ruby
image.cvt_color(RbCV::COLOR_BGR2GRAY) == image.cvt_color(:bgr2gray) # true

gray.threshold(0, 255, [:binary, :otsu]) # THRESH_BINARY | THRESH_OTSU
image.imencode(".jpg", params: { jpeg_quality: 90 }) # [IMWRITE_JPEG_QUALITY, 90]
```

- The symbol is the name in lower case, without the part that all constants of the group have in common: `COLOR_BGR2GRAY` is `:bgr2gray`, `FONT_HERSHEY_PLAIN` is `:hershey_plain`, and `CHAIN_APPROX_SIMPLE` is `:approx_simple`.
- A symbol cannot begin with a digit, so a word of the group stays: `ROTATE_90_CLOCKWISE` is `:rotate_90_clockwise`.
- Types of a `Mat` keep their whole name: `:cv_8uc3`. `CV_32F` is `:cv_32fc1`.
- An `Array` combines flags, and may contain numbers: `[4, :fixed_range]`.
- `flip` takes `:horizontal`, `:vertical` and `:both`, and the thickness in drawing `:filled`.
- The settings of image files and videos can be a `Hash`.
- Results are still numbers: `image.type == RbCV::CV_8UC3`.
- An unknown symbol raises `ArgumentError`, with names that are similar.

## Results

Outputs are what the method returns. Methods do not change their arguments or the receiver, except where OpenCV says that a function modifies its input, such as in [drawing](#drawing), and `fill` and `[]=`.

**One output** is the result itself: `image.gaussian_blur([5, 5], 0)` is a `Mat`.

**Several outputs** are one object, whose members have the names of the outputs in OpenCV. The value that the C++ function returns also gets a name. The object is not an `Array`, so `a, b = ...` does not take it apart:

```ruby
result = gray.min_max_loc
result.max_val
result.max_loc.x

gray.min_max_loc => { min_val:, max_val: } # only what you need

gray.threshold(0, 255, :otsu).value # the threshold that Otsu's method chose
gray.threshold(0, 255, :otsu).image
```

**Detectors that find several things** return an `Array` with one object for each of them, where OpenCV has a matrix with one row for each, or several lists. The `Array` is empty when nothing was found; Python often gives `None`.

```ruby
gray.hough_circles(:gradient, 1, 20, param2: 30).each do |circle|
  image.circle(circle.center, circle.radius.round, [0, 255, 0])
end

gray.canny(50, 150).hough_lines_p(1, Math::PI / 180, 50).each do |line|
  image.line(line.pt1, line.pt2, [0, 0, 255])
end
```

**A `bool` for success** is never returned. If "no" is a normal answer, as when nothing was found, the result is `nil`. If it means that something failed, `RbCV::Error` is raised.

```ruby
corners = gray.find_chessboard_corners([7, 7])
puts "no chessboard" unless corners
```

Markers and codes keep their lists, because other methods take them as they are: `Aruco::ArucoDetector#detect_markers` returns one object with `corners`, `ids` and `rejected_img_points`.

## Results that differ from OpenCV's

Here the values are not only in another form. Consider this when you port code that computes with them.

| Method | OpenCV | RbCV |
|---|---|---|
| `convexity_defects` | The depth is an integer, 256 times the distance | `depth` is the distance in pixels |
| `find_ellipses` | Half of the lengths of the axes, and radians | `box` is a `RotatedRect`: whole lengths, and degrees |
| `XImgProc::EdgeDrawing#detect_ellipses` | Circles have a radius, and ellipses half of the lengths of the axes | `RotatedRect` for both; a circle has the same width and height |
| `hough_lines_point_set` | The votes come first | `HoughLine` has the members `rho`, `theta` and `votes`, as in the other methods |
| `connected_components_with_stats` | The number of labels, and the matrices `stats` and `centroids` | `components`, where the index is the label. The first one is the background, as in OpenCV |
| `FaceDetectorYN#detect` | A row of 15 numbers for each face | `DetectedFace` with a `Rect` of Integers |
| `find_contours` | Points | `Contour` objects |
| `mean`, `sum`, `trace` | Always four numbers | An `Array` with one number for each channel: `gray.mean` is `[89.3]` |
| `mean_std_dev` | Matrices | `mean` and `stddev` are an `Array` with one number for each channel |
| `clip_line` | Changes its arguments and returns a `bool` | The new line, or `nil` |

## Mat

```ruby
black = RbCV::Mat.new(480, 640, :cv_8uc3) # rows, columns, type; filled with 0
matrix = RbCV::Mat.from_array([[1.0, 2.0], [3.0, 4.0]], :cv_64fc1)
matrix.to_a
matrix.shape   # [rows, cols]; the channels are not part of it, as they are in NumPy
black.channels
```

| C++ or NumPy | RbCV |
|---|---|
| `Mat::zeros(rows, cols, type)` | `RbCV::Mat.new(rows, cols, type)` |
| `Mat::eye(3, 3, CV_64F)` | `RbCV::Mat.new(3, 3, :cv_64fc1).set_identity` |
| `Mat(rows, cols, type, Scalar(255, 0, 0))` | `RbCV::Mat.new(rows, cols, type, [255, 0, 0])` |
| `img.at<Vec3b>(y, x)`, `img[y, x]` | `image[x, y]`, an `Array` with one number for each channel. **x comes first** |
| `img.at<Vec3b>(y, x) = Vec3b(0, 0, 255)`, `img[y, x] = (0, 0, 255)` | `image[x, y] = [0, 0, 255]` |
| `img(Rect(x, y, w, h))`, `img[y:y+h, x:x+w]` | `image.crop(x, y, w, h)` or `image.crop(rect)`. **It is a copy** |
| `img = 0`, `img.setTo(color)` | `image.fill(0)`, `image.fill(color)` |
| `img.setTo(color, mask)`, `img[mask > 0] = color` | `image.fill(color, mask)` |
| `a + b`, `a - b`, `a & b`, `a > 10` | `a.add(b)`, `a.subtract(b)`, `a.bitwise_and(b)`, `a.compare(10, :gt)` |
| `a.mul(b)` | `a.multiply(b)` |
| `a * b` for matrices, `a @ b` | `a.gemm(b, 1, nil, 0)` |
| `a.t()`, `a.inv()` | `a.transpose`, `a.invert.matrix` |
| `src.convertTo(dst, CV_32F, 1 / 255.0)` | `src.convert_to(:cv_32fc1, 1 / 255.0)`. The channels stay as they are |
| `img.clone()`, `img.copy()` | `image.dup` |
| `img.size()` | `image.size`, a `Size`; also `image.width` and `image.height` |
| `img.data`, `img.tobytes()` | `image.to_binary`, and `RbCV::Mat.from_binary(data, rows, cols, type)` |

- There are no operators such as `+`. In Ruby they would not show whether they saturate, or whether `*` is a product of matrices.
- A `Mat` never shares its pixels with another one. Drawing on the result of `crop` does not change the original, although it does in C++ and NumPy.
- Assigning many pixels one by one is slow. Use a mask, or make a `Mat` from an `Array` or a `String`.
- `==` tells whether two `Mat` objects have the same shape, type and values. Use `compare` for one result for each pixel.
- `b = a` is the same object, as always in Ruby.

## Colors and numbers

Colors are in the order blue, green, red, as in OpenCV.

**In arithmetic, one number stands for all channels**, as in `cv::add(image, 10, dst)`. In C++, `cv::Scalar(10)` and `image + 10` change only the first channel.

```ruby
image.add(10)          # all channels
image.add([10, 0, 0])  # only blue
image.in_range([0, 0, 200], [50, 50, 255])
```

`fill`, `[]=` and the color of `Mat.new` work in the same way. They take one number for all channels, or as many numbers as there are channels:

```ruby
image.fill([255, 0, 0])             # the whole image
image.fill(0, mask: image.in_range([200, 0, 0], [255, 50, 50]))
image[10, 20] = [0, 0, 255]         # one pixel: x, y
```

In drawing, one number is `Scalar(number)`, as in OpenCV: `image.circle([9, 9], 5, 255)` is blue.

## Points, sizes and rectangles

Results are `RbCV::Point` (`x`, `y`), `Point3`, `Size` (`width`, `height`), `Rect` (`x`, `y`, `width`, `height`), `RotatedRect`, `LineSegment` (`pt1`, `pt2`) and `TermCriteria`. They are `Data` objects, and cannot be changed:

```ruby
rect = RbCV::Rect.new(10, 20, 30, 40)
rect.with(width: 50)
x, y, width, height = *rect # with the *
rect => { x:, width: }
rect.to_a
RbCV::Point.new(1.6, 2.4).round
```

A `Point` is not equal to an `Array`: compare `point.to_a == [1, 2]`.

`Contour` is for points with Integer coordinates. It is `Enumerable`, and has the functions for shapes:

```ruby
contour = RbCV::Contour.new([[0, 0], [40, 0], [40, 30]])
contour.area
contour.map(&:x)
contour.min_area_rect.angle
```

Other points are a `Mat` with one point in each row. `Mat.from_points` makes one, and `Mat#points` gives its points:

```ruby
corners = gray.good_features_to_track(10, 0.01, 5).points # [Point, ...]
RbCV::Mat.from_points([[0.5, 1.5], [2.5, 3.5]])
```

As an argument, an `Array` of points works as it is. It does not matter whether the coordinates are Integers, except in drawing:

```ruby
corners = RbCV::Contour.new([[30, 30], [30, 190], [190, 190], [190, 30]])
matrix = corners.get_perspective_transform([[0, 0], [0, 99], [99, 99], [99, 0]])
image.warp_perspective(matrix, [100, 100])
```

A `Mat` is never converted. OpenCV refuses one with Integers where it needs `CV_32F`.

## Drawing

Drawing changes the receiver and returns it, so calls can be chained. Draw on a copy to keep the original:

```ruby
marked = image.dup.circle([50, 50], 20, [0, 0, 255]).put_text("here", [10, 20], :hershey_plain, 1, [255, 255, 255])
```

Coordinates of pixels are Integers. The fraction of a Float is cut off, so use `round`: `image.circle(point.round, radius.round, color)`. Lists of points, as in `polylines`, raise `ArgumentError` for Floats.

## Classes

```ruby
clahe = RbCV::CLAHE.new(2.0, [8, 8])
clahe.clip_limit = 3
clahe.apply(gray)

orb = RbCV::ORB.new(nfeatures: 500)
found = orb.detect_and_compute(gray, nil)
found.keypoints
found.descriptors
```

- The function that makes the object, such as `createCLAHE`, has the arguments of `new`.
- `VideoCapture`, `VideoWriter` and `FileStorage` are open after `new`; there is no second step. Use the block form of `open`, which closes them.
- `VideoCapture` is `Enumerable` and yields the frames, `VideoWriter` has `<<`, and `FileNode` is `Enumerable` too. `VideoCapture#read` returns the frame, or `nil` at the end.
- `VideoCapture` has `width`, `height`, `fps` and `frame_count`. The other properties are read with `get`, as in OpenCV.
- Most objects cannot be copied with `dup`. Those that only hold settings can, such as `SimpleBlobDetector::Params`, and so can a `DescriptorMatcher`. `cv::DescriptorMatcher::clone(true)` is `matcher.copy(true)`.
- `file["name"].value` reads a node of a `FileStorage` as a number, a `String`, a `Mat`, an `Array` or a `Hash`, and is `nil` if there is none.

```ruby
RbCV::FileStorage.open("camera.yml", :write) { |file| file.write("matrix", matrix) }
RbCV::FileStorage.open("camera.yml", :read) { |file| file["matrix"].mat }
```

## Errors

| Error | When |
|---|---|
| `RbCV::Error` | OpenCV raised a `cv::Exception`, or something failed: a file that cannot be read or written, a video that cannot be opened, equations without a solution |
| `TypeError` | An argument has the wrong class |
| `ArgumentError` | An argument is missing or unknown, or its value would crash OpenCV |
| `IndexError` | `image[x, y]` is outside of the image |
| `FrozenError` | Drawing on a frozen `Mat` |

- `RbCV::Mat.imread` raises for a file that is missing or no image. OpenCV returns an empty image.
- Some arguments that OpenCV accepts and then crashes, never finishes or writes outside its memory are refused.

## Threads

- Methods that do not modify a `Mat` run without the GVL, so other Ruby threads continue. Do not draw on a `Mat` while another thread uses it.
- An object such as `ORB` or `VideoCapture` raises `RbCV::Error` when two threads use it at the same time. Make one for each thread.

## What is missing

- What only makes sense in C++: templates, `Mat::ptr`, iterators, matrix expressions, and the classes for writing algorithms or layers.
- `UMat`, CUDA and the other interfaces for GPUs. OpenCV may still use OpenCL by itself; see `RbCV::OCL`.
- Second overloads that differ only in C++ types, and a few functions that always crash in OpenCV 5.1.
- Text recognition with Tesseract and the OCR decoders of the module text. `DNN::TextRecognitionModel` recognizes text with a neural network.
- The modules of opencv_contrib that your OpenCV was built without. `RbCV::CONTRIB_MODULES` lists those that you have.
- Windows, if OpenCV was built without a GUI: `imshow` raises `RbCV::Error`.
