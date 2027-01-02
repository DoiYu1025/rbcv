# Arguments and symbols

In the examples, `image` is a BGR image and `gray` a grayscale one.

## Order of the arguments

The order and the defaults are those of the C++ function, without the receiver and without the outputs such as `dst`. Positions in Python can differ, because Python puts optional outputs such as `dst` between the arguments.

```ruby
gray.canny(50, 150)
image.gaussian_blur([5, 5], 0)
```

## Keyword arguments

Every argument can be a keyword. This is the best way to skip the ones before it.

```ruby
image.gaussian_blur([5, 5], 0, border_type: :reflect)
image.resize(fx: 0.5, fy: 0.5)
```

`nil` stands for the default value. It also means "no mask" or "no matrix", like `cv::noArray()` or `None`.

```ruby
image.gaussian_blur([5, 5], 0, nil, :reflect)
```

Some functions read and write the same argument, such as the mask of `cv::grabCut`. OpenCV needs it even when you have none. In RbCV, use keywords and leave it out:

```ruby
image.grab_cut(rect: [20, 20, 200, 200], iter_count: 1, mode: :init_with_rect).mask
```

The names of the arguments are in the [method search](/reference/methods), in the documentation that irb shows, and in `ri RbCV::Mat#grab_cut`.

## C++ types and Ruby values

| C++ | RbCV |
|---|---|
| `Point(1, 2)` | `[1, 2]` or a `Point` |
| `Size(5, 5)` | `[5, 5]` or a `Size` |
| `Rect(0, 0, 9, 9)` | `[0, 0, 9, 9]` or a `Rect` |
| `Scalar(255, 0, 0)` | `[255, 0, 0]` or one number |
| `Range(1, 5)` | `1...5` |
| `TermCriteria(COUNT + EPS, 30, 0.01)` | `[[:count, :eps], 30, 0.01]` |
| `std::vector<Point2f>`, or `np.float32([[0, 0], ...])` in Python | `[[0, 0], [0.5, 1]]`, an `Array` of `Point`, a `Contour` or a `Mat`. See [Points as arguments](./shapes#points-as-arguments) |
| A small matrix, as in `cv::filter2D` or for a camera | `[[0, -1, 0], [-1, 5, -1], [0, -1, 0]]` or a `Mat` |
| `std::vector<Mat>` | An `Array` of `Mat` |
| `flann::KDTreeIndexParams(4)` | `{ algorithm: :kdtree, trees: 4 }` |
| A callback and `void* userdata` | A block |

## Symbols for constants

Where OpenCV takes one of its constants, a symbol works too. The [symbol search](/reference/symbols) has the symbols for every argument.

```ruby
image.cvt_color(RbCV::COLOR_BGR2GRAY) == image.cvt_color(:bgr2gray) # true

gray.threshold(0, 255, [:binary, :otsu]) # THRESH_BINARY | THRESH_OTSU
image.imencode(".jpg", params: { jpeg_quality: 90 }) # [IMWRITE_JPEG_QUALITY, 90]
```

The symbol is the name in lower case, without the part that all constants of the group have in common.

| Constant | Symbol | Note |
|---|---|---|
| `COLOR_BGR2GRAY` | `:bgr2gray` | |
| `FONT_HERSHEY_PLAIN` | `:hershey_plain` | |
| `CHAIN_APPROX_SIMPLE` | `:approx_simple` | |
| `ROTATE_90_CLOCKWISE` | `:rotate_90_clockwise` | A symbol cannot begin with a digit, so a word of the group stays |
| `CV_8UC3` | `:cv_8uc3` | Types of a `Mat` keep their whole name |
| `CV_32F` | `:cv_32fc1` | |

- An `Array` combines flags, and may contain numbers: `[4, :fixed_range]`.
- `flip` takes `:horizontal`, `:vertical` and `:both`.
- The thickness in drawing can be `:filled`.
- The settings for writing image files and videos can be a `Hash`.
- Only arguments take symbols. Results are numbers, so compare them with a constant: `image.type == RbCV::CV_8UC3`.
- An unknown symbol raises `ArgumentError`, and the message suggests similar names.
