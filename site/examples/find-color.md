# Find things by color

Mark everything red in a photo and get its position.

<Figures :items="[
  ['balls.png', 'balls.png'],
  ['red-mask.png', 'The mask: white where the image is red'],
  ['red-found.png', 'The result'],
]" />

## The program

::: code-group

```ruby [Ruby]
require "rbcv"

image = RbCV::Mat.imread("balls.png")
hsv = image.cvt_color(:bgr2hsv)

# The hue goes from 0 to 179, and red is at both ends.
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

# The hue goes from 0 to 179, and red is at both ends.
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

    // The hue goes from 0 to 179, and red is at both ends.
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

It prints:

<<< @/output/find-color.txt

## How it works

1. `cvt_color(:bgr2hsv)` separates the hue from the brightness, so that one range covers a color in light and in shade.
2. `in_range` makes a mask, which is 255 where all three channels are in the range and 0 elsewhere.
3. `find_contours` follows the edge of each white area. `:external` leaves out holes, such as the highlights here.
4. `bounding_rect` gives the smallest upright rectangle around a contour.

## Changing the program

| To | Write |
|---|---|
| Find green | `hsv.in_range([40, 80, 60], [80, 255, 255])` |
| Find yellow | `hsv.in_range([20, 120, 100], [35, 255, 255])` |
| Find blue | `hsv.in_range([100, 120, 80], [130, 255, 255])` |
| Save what was found | `image.crop(rect).imwrite("ball.png")` before drawing |
| Remove small specks | `mask.morphology_ex(:open, RbCV::Mat.structuring_element(:rect, [3, 3]))` |

To try this on your own images, use [find_color.rb](https://github.com/Doiyun/rbcv/blob/main/examples/find_color.rb).
