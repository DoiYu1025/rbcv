# OpenCV との違い

RbCV では OpenCV 5 の機能を使えますが、Ruby らしく書けるように、呼び出し方や戻り値を変えている部分があります。C++ や Python で OpenCV を使ったことがある方や、[OpenCV のドキュメント](https://docs.opencv.org/5.x/)やチュートリアルを見ながら書く方に向けて、その違いを説明します。

## コードの比較

同じ処理を Python と Ruby で書くと、次のようになります。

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

## 主な違い

| 内容 | Python の OpenCV | RbCV |
|---|---|---|
| [名前](./names) | `cv.GaussianBlur(image, (5, 5), 0)` | `image.gaussian_blur([5, 5], 0)` |
| [定数](./arguments#定数の代わりのシンボル) | `cv.COLOR_BGR2GRAY` | `:bgr2gray` |
| [複数の戻り値](./results) | `_, binary = cv.threshold(...)` | `gray.threshold(...).image` |
| [1 つの画素](./mat) | `image[y, x]` | `image[x, y]` |
| [画像の切り抜き](./mat) | `image[y:y+h, x:x+w]`（元の画像と画素を共有する） | `image.crop(x, y, w, h)`（コピーを作る） |
| [足し算](./mat) | `a + b` | `a.add(b)` |
| [点と四角形](./shapes) | `(x, y)`、`(x, y, w, h)` | `Point`、`Rect`（引数では配列も使える） |
| [読み込みの失敗](./classes#例外) | `cv.imread` が `None` を返す | `RbCV::Error` が発生する |

戻り値の中には形だけでなく[値や単位も OpenCV と違うもの](./results#値や単位が-opencv-と違うもの)があります。[対応していない機能](./missing)もあります。

## 関数を 1 つずつ調べる

OpenCV での名前が分かっていれば、[メソッドの検索](/ja/reference/methods)で RbCV での名前、引数、戻り値を調べられます。
