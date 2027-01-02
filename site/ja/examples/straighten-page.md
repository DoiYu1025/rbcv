# 書類の写真をまっすぐにする

写真の中から紙を見つけて、真上から見た形に直します。

<Figures :items="[
  ['page.png', 'page.png'],
  ['page-corners.png', '見つけた四隅'],
  ['page-straight.png', '結果'],
]" />

## プログラム

::: code-group

```ruby [Ruby]
require "rbcv"

image = RbCV::Mat.imread("page.png")
mask = image.cvt_color(:bgr2gray).gaussian_blur([5, 5], 0).threshold(0, 255, :otsu).image
outline = mask.find_contours(:external, :approx_simple).contours.max_by(&:area)
corners = outline.approx_poly_dp(0.02 * outline.arc_length(true), true).to_a
abort "The page does not have four corners" unless corners.size == 4

# x + y は左上で、y - x は右上で最も小さくなる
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

# x + y は左上で、y - x は右上で最も小さくなる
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

    // x + y は左上で、y - x は右上で最も小さくなる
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

## 仕組み

1. 紙は机より明るいので、`threshold` に `:otsu` を指定すると分けられます。先にぼかして、ノイズを減らしておきます。
2. 最も大きい輪郭が紙です。`approx_poly_dp` で四隅の点だけにします。
3. 四隅の点は決まった順には並んでいないので、座標をもとに、どの角かを見分けます。
4. `get_perspective_transform` で、四隅を 400x560 の画像の四隅に移す行列を求めます。`warp_perspective` で、その行列をすべての画素に当てはめます。

## 変えてみる

| したいこと | 書き方 |
|---|---|
| ほかの縦横比の紙に合わせる | 2 か所の 400x560 を別の大きさにする |
| 文字を読みやすくする | 結果に `cvt_color(:bgr2gray).adaptive_threshold(255, :gaussian_c, :binary, 31, 15)` |
| 明るい机の上の明るい紙を見つける | `threshold` の代わりに `adaptive_threshold` か `canny` |

[scan_document.rb](https://github.com/Doiyun/rbcv/blob/main/examples/scan_document.rb) では、紙の大きさも写真から求めます。
