# 戻り値

処理の結果はすべて戻り値で受け取ります。レシーバーや引数が書き換わるのは、`fill` と `[]=`、それに[描画](./shapes#描画)のように OpenCV でも入力を書き換えることになっている処理だけです。

例の `image` は BGR のカラー画像、`gray` はグレースケール画像です。

## 結果が 1 つのとき

結果がそのまま返ります。たとえば `image.gaussian_blur([5, 5], 0)` は `Mat` を返します。

## 結果が複数あるとき

すべての結果を持つオブジェクトが 1 つ返ります。

```ruby
result = gray.min_max_loc
result.max_val
result.max_loc.x

gray.threshold(0, 255, :otsu).value # 大津の方法で決まったしきい値
gray.threshold(0, 255, :otsu).image
```

項目名は OpenCV の出力引数の名前です。C++ の関数自体の戻り値にも名前を付けています。メソッドごとの項目名は[メソッドの検索](/ja/reference/methods)で調べられます。

配列ではないので、`a, b = ...` のようには受け取れません。必要なものだけを取り出すには、次のように書きます。

```ruby
gray.min_max_loc => { min_val:, max_val: }
```

## 複数のものを検出するとき

OpenCV は検出結果を 1 行 1 件の行列や、項目ごとに分かれた複数のリストで返します。RbCV では 1 件を 1 つのオブジェクトにまとめた配列が返ります。何も見つからなければ空の配列です（Python では `None` になることがよくあります）。

```ruby
gray.hough_circles(:gradient, 1, 20, param2: 30).each do |circle|
  image.circle(circle.center, circle.radius.round, [0, 255, 0])
end

gray.canny(50, 150).hough_lines_p(1, Math::PI / 180, 50).each do |line|
  image.line(line.pt1, line.pt2, [0, 0, 255])
end
```

ただし、マーカーやコードの検出結果は、ほかのメソッドにそのまま渡せるようにリストのままにしています。たとえば `Aruco::ArucoDetector#detect_markers` は `corners`、`ids`、`rejected_img_points` を持つオブジェクトを 1 つ返します。

## 成功したかどうか

OpenCV には成功したかどうかを `bool` で返す関数があります。RbCV ではこの `bool` を返しません。「見つからなかった」のように普通に起こることなら `nil` を返し、処理に失敗したなら `RbCV::Error` を発生させます。

```ruby
corners = gray.find_chessboard_corners([7, 7])
puts "チェスボードが見つかりません" unless corners
```

## 値や単位が OpenCV と違うもの

次のメソッドは受け取り方だけでなく、値や単位、データの持ち方も OpenCV と違います。結果を計算に使うコードを移植するときは注意してください。

| メソッド | OpenCV | RbCV |
|---|---|---|
| `convexity_defects` | くぼみの深さは、距離を 256 倍した整数 | `depth` は距離そのもの（単位は画素） |
| `find_ellipses` | 軸の長さは半分の値、角度はラジアン | `box` は `RotatedRect`。軸の長さは全長、角度は度 |
| `XImgProc::EdgeDrawing#detect_ellipses` | 円は半径、楕円は軸の半分の長さ | どちらも `RotatedRect`。円は幅と高さが等しい |
| `hough_lines_point_set` | 票数が先頭に入る | ほかの直線検出と同じく、`rho`、`theta`、`votes` を持つ `HoughLine` |
| `connected_components_with_stats` | ラベルの数と、行列の `stats` と `centroids` | `components` の配列。添え字がラベルの番号で、OpenCV と同じく先頭は背景 |
| `FaceDetectorYN#detect` | 1 つの顔につき 15 個の数値 | `DetectedFace`。顔を囲む四角形の座標は整数に丸めた値 |
| `find_contours` | 点のリスト | `Contour` の配列 |
| `mean`、`sum`、`trace` | いつも 4 個の数値 | チャンネルと同じ数の配列。`gray.mean` なら `[89.3]` |
| `mean_std_dev` | 行列 | `mean` と `stddev` は、チャンネルと同じ数の配列 |
| `clip_line` | 引数を書き換え、`bool` を返す | 切り取った線分。画像の範囲にかからなければ `nil` |
