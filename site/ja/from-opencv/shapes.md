# 点、四角形、描画

例の `image` は BGR のカラー画像、`gray` はグレースケール画像です。

## 点や四角形のクラス

点や四角形は次のクラスのオブジェクトで返ります。

| クラス | 項目 |
|---|---|
| `RbCV::Point` | `x`、`y` |
| `RbCV::Point3` | `x`、`y`、`z` |
| `RbCV::Size` | `width`、`height` |
| `RbCV::Rect` | `x`、`y`、`width`、`height` |
| `RbCV::RotatedRect` | `center`、`size`、`angle` |
| `RbCV::LineSegment` | `pt1`、`pt2` |
| `RbCV::TermCriteria` | `type`、`max_count`、`epsilon` |

どれも Ruby の `Data` で作っているので、後から値を変えることはできません。

```ruby
rect = RbCV::Rect.new(10, 20, 30, 40)
rect.with(width: 50)
x, y, width, height = *rect # * が必要です
rect => { x:, width: }
rect.to_a
RbCV::Point.new(1.6, 2.4).round
```

`Point` と配列を `==` で比べても等しくなりません。`point.to_a == [1, 2]` のように、配列に変換してから比べてください。

## 輪郭

`Contour` は座標が整数の点の集まりです。`Enumerable` なので `map` などが使え、面積などの図形の計算もできます。

```ruby
contour = RbCV::Contour.new([[0, 0], [40, 0], [40, 30]])
contour.area
contour.map(&:x)
contour.min_area_rect.angle
```

## 座標が整数でない点

座標が整数でない点は、1 行に 1 点を入れた `Mat` で表します。点の配列からは `Mat.from_points` で作り、`Mat#points` で点の配列に戻せます。

```ruby
corners = gray.good_features_to_track(10, 0.01, 5).points # [Point, ...]
RbCV::Mat.from_points([[0.5, 1.5], [2.5, 3.5]])
```

## 点の渡し方

引数には点の配列をそのまま渡せます。描画を除いて、座標が整数か小数かを気にする必要はありません。

```ruby
corners = RbCV::Contour.new([[30, 30], [30, 190], [190, 190], [190, 30]])
matrix = corners.get_perspective_transform([[0, 0], [0, 99], [99, 99], [99, 0]])
image.warp_perspective(matrix, [100, 100])
```

ただし、`Mat` を渡したときは型を変換しません。`CV_32F` が必要なところに整数の `Mat` を渡すと、OpenCV と同じくエラーになります。

## 描画

描画のメソッドはレシーバーの画像に直接描き込み、その画像自身を返します。そのため、続けて呼び出せます。元の画像を残したいときは、コピーに描いてください。

```ruby
marked = image.dup.circle([50, 50], 20, [0, 0, 255]).put_text("here", [10, 20], :hershey_plain, 1, [255, 255, 255])
```

画素の座標は整数です。小数を渡すと小数点以下が切り捨てられるので、`image.circle(point.round, radius.round, color)` のように `round` で丸めてください。`polylines` のように点のリストを渡すメソッドでは、小数があると `ArgumentError` が発生します。
