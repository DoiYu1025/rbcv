# Coming from OpenCV

RbCV has the functions of OpenCV 5, but not always in the same form. This guide is for people who know OpenCV from C++ or Python, or who follow [OpenCV's documentation](https://docs.opencv.org/5.x/) or a tutorial.

## An example

The same program in Ruby and Python:

::: code-group

```ruby [Ruby]
gray = image.cvt_color(:bgr2gray)
binary = gray.threshold(0, 255, :otsu).image
binary.find_contours(:external, :approx_simple).contours.each do |contour|
  image.rectangle(contour.bounding_rect, [0, 0, 255], thickness: 2) if contour.area > 100
end
```

```python [Python]
gray = cv.cvtColor(image, cv.COLOR_BGR2GRAY)
_, binary = cv.threshold(gray, 0, 255, cv.THRESH_OTSU)
contours, _ = cv.findContours(binary, cv.RETR_EXTERNAL, cv.CHAIN_APPROX_SIMPLE)
for contour in contours:
    if cv.contourArea(contour) > 100:
        x, y, w, h = cv.boundingRect(contour)
        cv.rectangle(image, (x, y), (x + w, y + h), (0, 0, 255), 2)
```

:::

## The main differences

| | OpenCV in Python | RbCV |
|---|---|---|
| [Names](./names) | `cv.GaussianBlur(image, (5, 5), 0)` | `image.gaussian_blur([5, 5], 0)` |
| [Constants](./arguments#symbols-for-constants) | `cv.COLOR_BGR2GRAY` | `:bgr2gray` |
| [Several results](./results) | `_, binary = cv.threshold(...)` | `gray.threshold(...).image` |
| [One pixel](./mat) | `image[y, x]` | `image[x, y]` |
| [Part of an image](./mat) | `image[y:y+h, x:x+w]`, which shares its pixels with the image | `image.crop(x, y, w, h)`, which is a copy |
| [Sums](./mat) | `a + b` | `a.add(b)` |
| [Points and rectangles](./shapes) | `(x, y)`, `(x, y, w, h)` | `Point`, `Rect`; arguments can be arrays |
| [A file that cannot be read](./classes#errors) | `cv.imread` returns `None` | `RbCV::Error` |

Some methods return [other values or units than OpenCV](./results#results-that-differ-from-opencv-s), and [some parts of OpenCV are missing](./missing).

## Look up a function

If you know the name in OpenCV, the [method search](/reference/methods) shows the name in RbCV, the arguments and the result.
