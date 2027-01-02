# Results

Methods return their outputs. They do not change their arguments or the receiver, except for `fill`, `[]=`, and functions that OpenCV describes as modifying their input, such as in [drawing](./shapes#drawing).

In the examples, `image` is a BGR image and `gray` a grayscale one.

## One output

The method returns it as it is: `image.gaussian_blur([5, 5], 0)` is a `Mat`.

## Several outputs

The method returns one object that has all of them.

```ruby
result = gray.min_max_loc
result.max_val
result.max_loc.x

gray.threshold(0, 255, :otsu).value # the threshold that Otsu's method chose
gray.threshold(0, 255, :otsu).image
```

The members have the names of the outputs in OpenCV. The value that the C++ function itself returns also gets a name. The [method search](/reference/methods) shows the members for each method.

The object is not an `Array`, so `a, b = ...` does not take it apart. To take only what you need, write:

```ruby
gray.min_max_loc => { min_val:, max_val: }
```

## Detectors that find several things

OpenCV returns a matrix with one row for each thing, or several lists. RbCV returns an `Array` with one object for each thing. The `Array` is empty when nothing was found, where Python often gives `None`.

```ruby
gray.hough_circles(:gradient, 1, 20, param2: 30).each do |circle|
  image.circle(circle.center, circle.radius.round, [0, 255, 0])
end

gray.canny(50, 150).hough_lines_p(1, Math::PI / 180, 50).each do |line|
  image.line(line.pt1, line.pt2, [0, 0, 255])
end
```

Markers and codes keep their lists, because other methods take them as they are: `Aruco::ArucoDetector#detect_markers` returns one object with `corners`, `ids` and `rejected_img_points`.

## Success or failure

Some functions of OpenCV return a `bool` for success. RbCV never returns it. If "no" is a normal answer, as when nothing was found, the result is `nil`. If something failed, the method raises `RbCV::Error`.

```ruby
corners = gray.find_chessboard_corners([7, 7])
puts "no chessboard" unless corners
```

## Results that differ from OpenCV's

These methods return other values or units, or hold the data in another way. Check them when you port code that computes with the results.

| Method | OpenCV | RbCV |
|---|---|---|
| `convexity_defects` | The depth is an integer, 256 times the distance | `depth` is the distance in pixels |
| `find_ellipses` | Half the length of each axis, and the angle in radians | `box` is a `RotatedRect`, with whole lengths and the angle in degrees |
| `XImgProc::EdgeDrawing#detect_ellipses` | Circles have a radius, and ellipses half the length of each axis | `RotatedRect` for both; a circle has the same width and height |
| `hough_lines_point_set` | The votes come first | `HoughLine` with `rho`, `theta` and `votes`, as in the other methods for lines |
| `connected_components_with_stats` | The number of labels, and the matrices `stats` and `centroids` | An `Array` in `components`, where the index is the label. The first one is the background, as in OpenCV |
| `FaceDetectorYN#detect` | 15 numbers for each face | `DetectedFace`. The coordinates of its rectangle are rounded to Integers |
| `find_contours` | Lists of points | An `Array` of `Contour` |
| `mean`, `sum`, `trace` | Always four numbers | An `Array` with one number for each channel: `gray.mean` is `[89.3]` |
| `mean_std_dev` | Matrices | `mean` and `stddev` are an `Array` with one number for each channel |
| `clip_line` | Changes its arguments and returns a `bool` | The new line, or `nil` if no part of it is in the image |
