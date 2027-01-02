# 図形の輪郭を描いて見分ける

画像の中の図形に輪郭を描き、角の数で図形を見分けます。

<Figures :items="[
  ['shapes.png', 'shapes.png'],
  ['shapes-mask.png', 'threshold の結果'],
  ['shapes-found.png', '結果（数字は角の数）'],
]" />

## プログラム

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

実行すると、図形ごとに角の数と面積が次のように表示されます。

<<< @/output/outlines.txt

## 処理の流れ

1. `threshold` で画像を白黒にします。`:otsu` を指定すると、しきい値が自動で決まります。`find_contours` は白い部分の輪郭を探すので、`:binary_inv` を指定して暗い図形のほうを白くします。
2. `approx_poly_dp` で、輪郭を少ない点で表し直します。残った点が図形の角です。ここでは、輪郭の長さの 2% までのずれを許しています。
3. 円と楕円には角がありません。表示されているのは、曲線を近似するのに使った直線の本数です。

`threshold` は、白黒にした画像と、自動で決まったしきい値をまとめて返します。戻り値を `result` とすると、画像は `result.image`、しきい値は `result.value` で取り出せます。

## プログラムの変更例

| したいこと | 書き方 |
|---|---|
| 暗い背景にある明るい図形を見つける | `:binary_inv` の代わりに `:binary` を指定する |
| 図形を数える | `contours.size` |
| 小さい図形を除く | `contours.reject { \|contour\| contour.area < 100 }` |
| 重心を求める | `moments = contour.moments` を実行し、`moments.m10 / moments.m00` と `moments.m01 / moments.m00` を計算する |
| 傾いた四角形で囲む | `contour.min_area_rect` |

手元の画像で試すときは、サンプルプログラムの [contours.rb](https://github.com/Doiyun/rbcv/blob/main/examples/contours.rb) が使えます。
