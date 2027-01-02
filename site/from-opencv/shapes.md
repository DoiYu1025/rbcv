# Points, rectangles and drawing

In the examples, `image` is a BGR image and `gray` a grayscale one.

## Classes of points and rectangles

Results are objects of these classes:

| Class | Members |
|---|---|
| `RbCV::Point` | `x`, `y` |
| `RbCV::Point3` | `x`, `y`, `z` |
| `RbCV::Size` | `width`, `height` |
| `RbCV::Rect` | `x`, `y`, `width`, `height` |
| `RbCV::RotatedRect` | `center`, `size`, `angle` |
| `RbCV::LineSegment` | `pt1`, `pt2` |
| `RbCV::TermCriteria` | `type`, `max_count`, `epsilon` |

They are `Data` objects, and cannot be changed:

```ruby
rect = RbCV::Rect.new(10, 20, 30, 40)
rect.with(width: 50)
x, y, width, height = *rect # needs the *
rect => { x:, width: }
rect.to_a
RbCV::Point.new(1.6, 2.4).round
```

A `Point` is not equal to an `Array`. Convert it first: `point.to_a == [1, 2]`.

## Contours

`Contour` is for points with Integer coordinates. It is `Enumerable`, and has the functions for shapes:

```ruby
contour = RbCV::Contour.new([[0, 0], [40, 0], [40, 30]])
contour.area
contour.map(&:x)
contour.min_area_rect.angle
```

## Points that are not Integers

Other points are a `Mat` with one point in each row. `Mat.from_points` makes one from an `Array`, and `Mat#points` turns it back into an `Array`:

```ruby
corners = gray.good_features_to_track(10, 0.01, 5).points # [Point, ...]
RbCV::Mat.from_points([[0.5, 1.5], [2.5, 3.5]])
```

## Points as arguments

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
