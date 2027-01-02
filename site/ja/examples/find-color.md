# 赤いボールを見つける

写真の中から赤いボールをすべて見つけ、印を付けて位置を調べます。

<Figures :items="[
  ['balls.png', 'balls.png'],
  ['red-mask.png', 'マスク（赤いところが白）'],
  ['red-found.png', '結果'],
]" />

## プログラム

::: code-group

```ruby [Ruby]
require "rbcv"

image = RbCV::Mat.imread("balls.png")
hsv = image.cvt_color(:bgr2hsv)

# 色相は 0 から 179 までで、赤はその両端にある
mask = hsv.in_range([0, 120, 100], [10, 255, 255])
          .bitwise_or(hsv.in_range([170, 120, 100], [179, 255, 255]))
mask.imwrite("red-mask.png")

mask.find_contours(:external, :approx_simple).contours.each do |contour|
  next if contour.area < 100

  rect = contour.bounding_rect
  image.rectangle(rect, [0, 0, 0], thickness: 3)
  puts "#{rect.width}x#{rect.height} at #{rect.x}, #{rect.y}"
end
image.imwrite("red-found.png")
```

```python [Python]
import cv2 as cv

image = cv.imread("balls.png")
hsv = cv.cvtColor(image, cv.COLOR_BGR2HSV)

# 色相は 0 から 179 までで、赤はその両端にある
mask = cv.bitwise_or(cv.inRange(hsv, (0, 120, 100), (10, 255, 255)),
                     cv.inRange(hsv, (170, 120, 100), (179, 255, 255)))
cv.imwrite("red-mask.png", mask)

contours, _ = cv.findContours(mask, cv.RETR_EXTERNAL, cv.CHAIN_APPROX_SIMPLE)
for contour in contours:
    if cv.contourArea(contour) < 100:
        continue

    x, y, width, height = cv.boundingRect(contour)
    cv.rectangle(image, (x, y, width, height), (0, 0, 0), thickness=3)
    print(f"{width}x{height} at {x}, {y}")
cv.imwrite("red-found.png", image)
```

```cpp [C++]
#include <iostream>
#include <opencv2/opencv.hpp>

int main() {
    cv::Mat image = cv::imread("balls.png"), hsv, low, high, mask;
    cv::cvtColor(image, hsv, cv::COLOR_BGR2HSV);

    // 色相は 0 から 179 までで、赤はその両端にある
    cv::inRange(hsv, cv::Scalar(0, 120, 100), cv::Scalar(10, 255, 255), low);
    cv::inRange(hsv, cv::Scalar(170, 120, 100), cv::Scalar(179, 255, 255), high);
    cv::bitwise_or(low, high, mask);
    cv::imwrite("red-mask.png", mask);

    std::vector<std::vector<cv::Point>> contours;
    cv::findContours(mask, contours, cv::RETR_EXTERNAL, cv::CHAIN_APPROX_SIMPLE);
    for (const auto& contour : contours) {
        if (cv::contourArea(contour) < 100) continue;

        cv::Rect rect = cv::boundingRect(contour);
        cv::rectangle(image, rect, cv::Scalar(0, 0, 0), 3);
        std::cout << rect.width << "x" << rect.height << " at " << rect.x << ", " << rect.y << "\n";
    }
    cv::imwrite("red-found.png", image);
}
```

:::

実行すると、見つけたボールの大きさと位置が次のように表示されます。

<<< @/output/find-color.txt

## 処理の流れ

1. `cvt_color(:bgr2hsv)` で、色相と明るさを分けた形式に変換します。明るいところも陰になったところも、1 つの範囲で指定できるようになります。
2. `in_range` でマスクを作ります。3 つのチャンネルの値がすべて範囲に入る画素は 255、それ以外の画素は 0 になります。
3. `find_contours` で、マスクの白い部分の輪郭を取り出します。`:external` を指定すると、光の反射でできた穴など、内側の輪郭を除けます。
4. `bounding_rect` で、輪郭を囲む最小の四角形を求めます。この四角形は傾きません。

## プログラムの変更例

| したいこと | 書き方 |
|---|---|
| 緑のボールを見つける | `hsv.in_range([40, 80, 60], [80, 255, 255])` |
| 黄色のボールを見つける | `hsv.in_range([20, 120, 100], [35, 255, 255])` |
| 青いボールを見つける | `hsv.in_range([100, 120, 80], [130, 255, 255])` |
| 見つけたボールを切り抜いて保存する | 四角形を描き込む前に `image.crop(rect).imwrite("ball.png")` を実行する |
| マスクの細かいごみを消す | `mask.morphology_ex(:open, RbCV::Mat.structuring_element(:rect, [3, 3]))` |

手元の画像で試すときは、サンプルプログラムの [find_color.rb](https://github.com/Doiyun/rbcv/blob/main/examples/find_color.rb) が使えます。
