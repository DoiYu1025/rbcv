---
layout: home
hero:
  name: RbCV
  text: Ruby で使う OpenCV 5
  tagline: 画像処理、動画、ニューラルネットワークなど、OpenCV の機能を Ruby のメソッドとして使えます。
  image:
    src: /images/shapes-found.png
    alt: プログラムが見つけた図形。輪郭と角の数が描かれている
  actions:
    - theme: brand
      text: はじめる
      link: /ja/guide/getting-started
    - theme: alt
      text: 使用例
      link: /ja/examples/
    - theme: alt
      text: GitHub
      link: https://github.com/Doiyun/rbcv
features:
  - title: Ruby らしく書ける
    details: 関数は、画像や輪郭のメソッドになっています。結果は名前の付いたオブジェクトで返り、定数はシンボルでも書けます。
  - title: OpenCV のほぼ全機能
    details: 主要モジュールのすべてに対応しています。OpenCV に opencv_contrib が入っていれば、そのモジュールも使えます。
  - title: OpenCV の資料がそのまま役立つ
    details: 名前、引数、省略時の値は OpenCV に合わせているので、OpenCV の解説を見ながら書けます。
---

## 3 つの言語で見比べる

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

[プログラムの全体](/ja/examples/outlines)では角の数も数えます。
