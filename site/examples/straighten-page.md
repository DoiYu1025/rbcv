# Straighten a photo of a page

Find a sheet of paper in a photo and show it from straight above.

<Figures :items="[
  ['page.png', 'page.png'],
  ['page-corners.png', 'The corners that were found'],
  ['page-straight.png', 'The result'],
]" />

## The program

::: code-group

```ruby [Ruby]
require "rbcv"

image = RbCV::Mat.imread("page.png")
mask = image.cvt_color(:bgr2gray).gaussian_blur([5, 5], 0).threshold(0, 255, :otsu).image
outline = mask.find_contours(:external, :approx_simple).contours.max_by(&:area)
corners = outline.approx_poly_dp(0.02 * outline.arc_length(true), true).to_a
abort "The page does not have four corners" unless corners.size == 4

# x + y is smallest at the top left, and y - x at the top right.
top_left, bottom_right = corners.minmax_by { |point| point.x + point.y }
top_right, bottom_left = corners.minmax_by { |point| point.y - point.x }

from = RbCV::Contour.new([top_left, top_right, bottom_right, bottom_left])
matrix = from.get_perspective_transform([[0, 0], [400, 0], [400, 560], [0, 560]])
image.warp_perspective(matrix, [400, 560]).imwrite("page-straight.png")

corners.each { |corner| image.circle(corner, 9, [60, 90, 255], :filled) }
image.imwrite("page-corners.png")
```

```python [Python]
import sys
import cv2 as cv
import numpy as np

image = cv.imread("page.png")
gray = cv.GaussianBlur(cv.cvtColor(image, cv.COLOR_BGR2GRAY), (5, 5), 0)
_, mask = cv.threshold(gray, 0, 255, cv.THRESH_OTSU)
contours, _ = cv.findContours(mask, cv.RETR_EXTERNAL, cv.CHAIN_APPROX_SIMPLE)
outline = max(contours, key=cv.contourArea)
corners = cv.approxPolyDP(outline, 0.02 * cv.arcLength(outline, True), True).reshape(-1, 2)
if len(corners) != 4:
    sys.exit("The page does not have four corners")

# x + y is smallest at the top left, and y - x at the top right.
total = corners.sum(axis=1)
difference = corners[:, 1] - corners[:, 0]
top_left, bottom_right = corners[total.argmin()], corners[total.argmax()]
top_right, bottom_left = corners[difference.argmin()], corners[difference.argmax()]

before = np.float32([top_left, top_right, bottom_right, bottom_left])
after = np.float32([[0, 0], [400, 0], [400, 560], [0, 560]])
matrix = cv.getPerspectiveTransform(before, after)
cv.imwrite("page-straight.png", cv.warpPerspective(image, matrix, (400, 560)))

for x, y in corners:
    cv.circle(image, (int(x), int(y)), 9, (60, 90, 255), cv.FILLED)
cv.imwrite("page-corners.png", image)
```

```cpp [C++]
#include <algorithm>
#include <iostream>
#include <opencv2/opencv.hpp>

int main() {
    cv::Mat image = cv::imread("page.png"), gray, mask;
    cv::cvtColor(image, gray, cv::COLOR_BGR2GRAY);
    cv::GaussianBlur(gray, gray, cv::Size(5, 5), 0);
    cv::threshold(gray, mask, 0, 255, cv::THRESH_OTSU);

    std::vector<std::vector<cv::Point>> contours;
    cv::findContours(mask, contours, cv::RETR_EXTERNAL, cv::CHAIN_APPROX_SIMPLE);
    auto outline = *std::max_element(contours.begin(), contours.end(), [](const auto& a, const auto& b) {
        return cv::contourArea(a) < cv::contourArea(b);
    });
    std::vector<cv::Point> corners;
    cv::approxPolyDP(outline, corners, 0.02 * cv::arcLength(outline, true), true);
    if (corners.size() != 4) {
        std::cerr << "The page does not have four corners\n";
        return 1;
    }

    // x + y is smallest at the top left, and y - x at the top right.
    auto [top_left, bottom_right] = std::minmax_element(corners.begin(), corners.end(),
        [](const auto& a, const auto& b) { return a.x + a.y < b.x + b.y; });
    auto [top_right, bottom_left] = std::minmax_element(corners.begin(), corners.end(),
        [](const auto& a, const auto& b) { return a.y - a.x < b.y - b.x; });

    std::vector<cv::Point2f> before{*top_left, *top_right, *bottom_right, *bottom_left};
    std::vector<cv::Point2f> after{{0, 0}, {400, 0}, {400, 560}, {0, 560}};
    cv::Mat straight;
    cv::warpPerspective(image, straight, cv::getPerspectiveTransform(before, after), cv::Size(400, 560));
    cv::imwrite("page-straight.png", straight);

    for (const auto& corner : corners) cv::circle(image, corner, 9, cv::Scalar(60, 90, 255), cv::FILLED);
    cv::imwrite("page-corners.png", image);
}
```

:::

## How it works

1. The page is lighter than the desk, so `threshold` with `:otsu` separates them. The blur before it removes noise.
2. The largest contour is the page. `approx_poly_dp` reduces it to its four corners.
3. The corners come in no fixed order, so the program sorts them out by their coordinates.
4. `get_perspective_transform` computes the matrix that moves the four corners to those of a 400x560 image, and `warp_perspective` applies it to every pixel.

## Changing the program

| To | Write |
|---|---|
| Keep the proportions of another page | A size other than 400x560, in both places |
| Make the text clearer | `cvt_color(:bgr2gray).adaptive_threshold(255, :gaussian_c, :binary, 31, 15)` on the result |
| Find a light page on a light desk | `adaptive_threshold` or `canny` instead of `threshold` |

[scan_document.rb](https://github.com/Doiyun/rbcv/blob/main/examples/scan_document.rb) also measures the size of the page.
