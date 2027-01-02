---
layout: home
hero:
  name: RbCV
  text: OpenCV 5 for Ruby
  tagline: Image processing, video, neural networks and the rest of OpenCV, as Ruby methods.
  image:
    src: /images/shapes-found.png
    alt: Shapes that a program found, outlined and labeled with their number of corners
  actions:
    - theme: brand
      text: Get started
      link: /guide/getting-started
    - theme: alt
      text: Examples
      link: /examples/
    - theme: alt
      text: GitHub
      link: https://github.com/Doiyun/rbcv
features:
  - title: Written like Ruby
    details: Functions are methods of the image or contour they work on. Results are objects whose values have names, and you can write constants as symbols.
  - title: Nearly all of OpenCV
    details: All main modules, and those of opencv_contrib if your OpenCV has them.
  - title: OpenCV's documentation applies
    details: Names, arguments and default values follow OpenCV, so its tutorials are easy to translate.
---

## One example in three languages

::: code-group

```ruby [Ruby]
gray = image.cvt_color(:bgr2gray)
mask = gray.threshold(0, 255, [:binary_inv, :otsu]).image
contours = mask.find_contours(:external, :approx_simple).contours
image.draw_contours(contours, -1, [60, 90, 255], thickness: 4)
```

```python [Python]
gray = cv.cvtColor(image, cv.COLOR_BGR2GRAY)
_, mask = cv.threshold(gray, 0, 255, cv.THRESH_BINARY_INV | cv.THRESH_OTSU)
contours, _ = cv.findContours(mask, cv.RETR_EXTERNAL, cv.CHAIN_APPROX_SIMPLE)
cv.drawContours(image, contours, -1, (60, 90, 255), thickness=4)
```

```cpp [C++]
cv::cvtColor(image, gray, cv::COLOR_BGR2GRAY);
cv::threshold(gray, mask, 0, 255, cv::THRESH_BINARY_INV | cv::THRESH_OTSU);
cv::findContours(mask, contours, cv::RETR_EXTERNAL, cv::CHAIN_APPROX_SIMPLE);
cv::drawContours(image, contours, -1, cv::Scalar(60, 90, 255), 4);
```

:::

[The whole program](/examples/outlines) also counts the corners.
