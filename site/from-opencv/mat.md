# Mat and colors

In the examples, `image` is a BGR image.

::: warning Easy to get wrong
- In `image[x, y]`, x comes first. `img[y, x]` in Python and C++ is the other way around.
- `crop` returns a copy. Drawing on it does not change the original.
- `Mat` has no operators such as `+`.
:::

## Making a Mat

```ruby
black = RbCV::Mat.new(480, 640, :cv_8uc3) # rows, columns, type; filled with 0
matrix = RbCV::Mat.from_array([[1.0, 2.0], [3.0, 4.0]], :cv_64fc1)
matrix.to_a
matrix.shape   # [rows, cols] without the channels, unlike NumPy
black.channels
```

| C++ | RbCV |
|---|---|
| `Mat::zeros(rows, cols, type)` | `RbCV::Mat.new(rows, cols, type)` |
| `Mat(rows, cols, type, Scalar(255, 0, 0))` | `RbCV::Mat.new(rows, cols, type, [255, 0, 0])` |
| `Mat::eye(3, 3, CV_64F)` | `RbCV::Mat.new(3, 3, :cv_64fc1).set_identity` |

## Pixels and parts of an image

| C++ | Python | RbCV |
|---|---|---|
| `img.at<Vec3b>(y, x)` | `img[y, x]` | `image[x, y]`, an `Array` with one number for each channel |
| `img.at<Vec3b>(y, x) = Vec3b(0, 0, 255)` | `img[y, x] = (0, 0, 255)` | `image[x, y] = [0, 0, 255]` |
| `img(Rect(x, y, w, h))` | `img[y:y+h, x:x+w]` | `image.crop(x, y, w, h)` or `image.crop(rect)` |
| `img = 0`, `img.setTo(color)` | `img[:] = color` | `image.fill(0)`, `image.fill(color)` |
| `img.setTo(color, mask)` | `img[mask > 0] = color` | `image.fill(color, mask)` |

Assigning many pixels one by one is slow. Use a mask, or make a `Mat` from an `Array` or a `String`.

## Arithmetic

| | C++ | RbCV |
|---|---|---|
| Sum and difference | `a + b`, `a - b` | `a.add(b)`, `a.subtract(b)` |
| Product of each element | `a.mul(b)` | `a.multiply(b)` |
| Product of matrices | `a * b`, or `a @ b` in Python | `a.gemm(b, 1, nil, 0)` |
| Bitwise and | `a & b` | `a.bitwise_and(b)` |
| Comparing each element | `a > 10` | `a.compare(10, :gt)` |
| Transposed and inverse matrix | `a.t()`, `a.inv()` | `a.transpose`, `a.invert.matrix` |

There are no operators because they would not show whether they saturate, or whether `*` is a product of matrices.

`==` tells whether two `Mat` objects have the same shape, type and values. Use `compare` for one result for each pixel.

## Converting and copying

| | C++ | RbCV |
|---|---|---|
| Another type | `src.convertTo(dst, CV_32F, 1 / 255.0)` | `src.convert_to(:cv_32fc1, 1 / 255.0)`. The number of channels stays the same |
| A copy | `img.clone()`, or `img.copy()` in Python | `image.dup` |
| The size | `img.size()` | `image.size`, `image.width`, `image.height` |
| Raw pixels | `img.data`, or `img.tobytes()` in Python | `image.to_binary`. `RbCV::Mat.from_binary(data, rows, cols, type)` does the reverse |

Two `Mat` objects never share their pixels. But `b = a` does not copy an image: both names stand for the same `Mat`, as with any Ruby object.

## Colors and numbers

Colors are in the order blue, green, red, as in OpenCV.

In arithmetic, one number stands for all channels, as in `cv::add(image, 10, dst)`. In C++, `cv::Scalar(10)` and `image + 10` change only the first channel.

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

In drawing, one number is `Scalar(number)`, as in OpenCV. `image.circle([9, 9], 5, 255)` draws a blue circle.
