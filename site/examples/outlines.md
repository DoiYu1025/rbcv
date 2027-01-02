# Outline and recognize shapes

Draw around each shape and tell them apart by their corners.

<Figures :items="[
  ['shapes.png', 'shapes.png'],
  ['shapes-mask.png', 'After threshold'],
  ['shapes-found.png', 'The result, with the number of corners'],
]" />

## The program

::: code-group

```ruby [Ruby]
require "rbcv"

image = RbCV::Mat.imread("shapes.png")
mask = image.cvt_color(:bgr2gray).threshold(0, 255, [:binary_inv, :otsu]).image
mask.imwrite("shapes-mask.png")

contours = mask.find_contours(:external, :approx_simple).contours
contours.each do |contour|
  corners = contour.approx_poly_dp(0.02 * contour.arc_length(true), true).size
  image.draw_contours([contour], -1, [60, 90, 255], thickness: 4)

  box = contour.bounding_rect
  place = [box.x + (box.width / 2) - 12, box.y + (box.height / 2) + 12]
  image.put_text(corners.to_s, place, :hershey_simplex, 1, [255, 255, 255], thickness: 2)
  puts "#{corners} corners, area #{contour.area.to_i}"
end
image.imwrite("shapes-found.png")
```

```python [Python]
import cv2 as cv

image = cv.imread("shapes.png")
gray = cv.cvtColor(image, cv.COLOR_BGR2GRAY)
_, mask = cv.threshold(gray, 0, 255, cv.THRESH_BINARY_INV | cv.THRESH_OTSU)
cv.imwrite("shapes-mask.png", mask)

contours, _ = cv.findContours(mask, cv.RETR_EXTERNAL, cv.CHAIN_APPROX_SIMPLE)
for contour in contours:
    corners = len(cv.approxPolyDP(contour, 0.02 * cv.arcLength(contour, True), True))
    cv.drawContours(image, [contour], -1, (60, 90, 255), thickness=4)

    x, y, width, height = cv.boundingRect(contour)
    place = (x + width // 2 - 12, y + height // 2 + 12)
    cv.putText(image, str(corners), place, cv.FONT_HERSHEY_SIMPLEX, 1, (255, 255, 255), thickness=2)
    print(f"{corners} corners, area {int(cv.contourArea(contour))}")
cv.imwrite("shapes-found.png", image)
```

```cpp [C++]
#include <iostream>
#include <opencv2/opencv.hpp>

int main() {
    cv::Mat image = cv::imread("shapes.png"), gray, mask;
    cv::cvtColor(image, gray, cv::COLOR_BGR2GRAY);
    cv::threshold(gray, mask, 0, 255, cv::THRESH_BINARY_INV | cv::THRESH_OTSU);
    cv::imwrite("shapes-mask.png", mask);

    std::vector<std::vector<cv::Point>> contours;
    cv::findContours(mask, contours, cv::RETR_EXTERNAL, cv::CHAIN_APPROX_SIMPLE);
    for (const auto& contour : contours) {
        std::vector<cv::Point> corners;
        cv::approxPolyDP(contour, corners, 0.02 * cv::arcLength(contour, true), true);
        cv::drawContours(image, std::vector<std::vector<cv::Point>>{contour}, -1, cv::Scalar(60, 90, 255), 4);

        cv::Rect box = cv::boundingRect(contour);
        cv::Point place(box.x + box.width / 2 - 12, box.y + box.height / 2 + 12);
        cv::putText(image, std::to_string(corners.size()), place, cv::FONT_HERSHEY_SIMPLEX, 1,
                    cv::Scalar(255, 255, 255), 2);
        std::cout << corners.size() << " corners, area " << static_cast<int>(cv::contourArea(contour)) << "\n";
    }
    cv::imwrite("shapes-found.png", image);
}
```

:::

It prints:

<<< @/output/outlines.txt

## How it works

1. `threshold` makes the image black and white. `:otsu` chooses the limit automatically, and `:binary_inv` makes the dark shapes white, because `find_contours` looks for white areas.
2. `approx_poly_dp` replaces a contour with one that has fewer points. The points that are left are the corners. Here, the new contour may be off by 2% of the length of the outline.
3. A circle and an ellipse have no corners. The number shown for them is how many straight lines it took to follow the curve.

`threshold` returns two values, the image and the limit that Otsu's method chose: `result.image` and `result.value`.

## Changing the program

| To | Write |
|---|---|
| Find light shapes on a dark background | `:binary` instead of `:binary_inv` |
| Count the shapes | `contours.size` |
| Leave out small ones | `contours.reject { \|contour\| contour.area < 100 }` |
| Get the center | `moments = contour.moments`, then `moments.m10 / moments.m00` and `moments.m01 / moments.m00` |
| Get a rotated rectangle around it | `contour.min_area_rect` |

To try this on your own images, use [contours.rb](https://github.com/Doiyun/rbcv/blob/main/examples/contours.rb).
