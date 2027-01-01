# OpenCV との違い

[English](from-opencv.md)

RbCV では OpenCV 5 の機能を使えますが、Ruby らしく書けるように、呼び出し方や戻り値を変えている部分があります。このガイドでは、C++ や Python で OpenCV を使ったことがある方や、[OpenCV のドキュメント](https://docs.opencv.org/5.x/)やチュートリアルを見ながら書く方に向けて、その違いを説明します。

特定の関数を調べたいときは、OpenCV での名前を対応表で検索してください。RbCV での名前と戻り値が分かります（表は英語です）。

- [本体のモジュール](opencv-names.md)
- [追加モジュール（opencv_contrib）](opencv-names-contrib.md)

## 目次

- [コードの比較](#コードの比較)
- [名前の付け方](#名前の付け方)
- [引数](#引数)
- [定数の代わりのシンボル](#定数の代わりのシンボル)
- [戻り値](#戻り値)
- [値や単位が OpenCV と違うもの](#値や単位が-opencv-と違うもの)
- [Mat](#mat)
- [色と数値](#色と数値)
- [点・大きさ・四角形](#点大きさ四角形)
- [描画](#描画)
- [クラス](#クラス)
- [例外](#例外)
- [スレッド](#スレッド)
- [対応していない機能](#対応していない機能)

以下の例では、`image` は BGR のカラー画像、`gray` はグレースケール画像です。

## コードの比較

Python では次のように書く処理が、

```python
gray = cv.cvtColor(image, cv.COLOR_BGR2GRAY)
_, binary = cv.threshold(gray, 0, 255, cv.THRESH_OTSU)
contours, _ = cv.findContours(binary, cv.RETR_EXTERNAL, cv.CHAIN_APPROX_SIMPLE)
for contour in contours:
    if cv.contourArea(contour) > 100:
        x, y, w, h = cv.boundingRect(contour)
        cv.rectangle(image, (x, y), (x + w, y + h), (0, 0, 255), 2)
```

RbCV では次のようになります。

```ruby
gray = image.cvt_color(:bgr2gray)
binary = gray.threshold(0, 255, :otsu).image
binary.find_contours(:external, :approx_simple).contours.each do |contour|
  image.rectangle(contour.bounding_rect, [0, 0, 255], thickness: 2) if contour.area > 100
end
```

## 名前の付け方

メソッド名はスネークケースです。OpenCV の関数は、処理の対象になるオブジェクトのメソッドになっています。

| OpenCV | RbCV |
|---|---|
| 画像や行列を最初の引数に取る関数<br>`cv::GaussianBlur(src, dst, ...)` | `Mat` のメソッド<br>`src.gaussian_blur(...)` |
| 輪郭を最初の引数に取る関数<br>`cv::arcLength(contour, true)` | `Contour` のメソッド（座標が整数でない点にも使えるよう、`Mat` にもあります）<br>`contour.arc_length(true)` |
| `Mat` を作る関数や、複数の `Mat` を対等に扱う関数<br>`cv::imread(path)`、`cv::merge(channels, dst)` | `Mat` のクラスメソッド<br>`RbCV::Mat.imread(path)`、`RbCV::Mat.merge(channels)` |
| 対象を持たない関数<br>`cv::getTickCount()` | `RbCV` のモジュール関数<br>`RbCV.tick_count` |
| 名前空間の中のクラス<br>`cv::dnn::Net`、`cv::ml::SVM` | モジュールの中のクラス<br>`RbCV::DNN::Net`、`RbCV::ML::SVM` |
| 名前空間の中にある、画像を処理する関数<br>`cv::ximgproc::thinning(src, dst)` | ほかと同じく `Mat` のメソッド<br>`src.thinning` |
| `cv::fisheye::undistortImage(...)` | 名前空間の名前が先頭に付きます<br>`mat.fisheye_undistort_image(...)` |
| `cv::createCLAHE(2.0)`、`cv::ORB::create(1000)` | `RbCV::CLAHE.new(2.0)`、`RbCV::ORB.new(1000)` |
| `getClipLimit()`、`setClipLimit(3)` | `clip_limit`、`clip_limit = 3` |
| `setInput(blob, "x")`（引数が 2 つ以上の設定） | `set_input(blob, "x")` |
| `isContourConvex(contour)`、`ocl::useOpenCL()` | `contour.convex?`、`RbCV::OCL.use_opencl?` |
| `isOpened()`、`release()` | `open?`、`close` |
| `operator()` | `apply` |

名前に `get` は付きません。例外は `get_affine_transform` と `get_perspective_transform` の 2 つです。どちらも `warp_affine` や `warp_perspective` に渡す行列を求めるメソッドで、`get` を外すと、点を変換する `perspective_transform` と区別できなくなるためです。

定数の名前は OpenCV と同じです。`cv::COLOR_BGR2GRAY` は `RbCV::COLOR_BGR2GRAY`、`cv::dnn::DNN_BACKEND_OPENCV` は `RbCV::DNN::DNN_BACKEND_OPENCV` と書きます。ただし、`enum class` の値には、その名前が先頭に付きます。たとえば `cv::OdometryType::DEPTH` は `RbCV::ODOMETRY_TYPE_DEPTH` です。`cv::TermCriteria::EPS` も同じように `RbCV::TERM_CRITERIA_EPS` になります。

## 引数

引数の順番と省略時の値は、C++ の関数と同じです。ただし、レシーバーになる画像と、出力を受け取る引数（`dst` など）は渡しません。Python では `dst` などの省略できる出力が途中に入るので、位置がずれることがあります。

```ruby
gray.canny(50, 150)
image.gaussian_blur([5, 5], 0)

# どの引数もキーワードで渡せます。途中の引数を省略したいときに便利です。
image.gaussian_blur([5, 5], 0, border_type: :reflect)
image.resize(fx: 0.5, fy: 0.5)

# nil を渡すと省略時の値になります。マスクや行列を使わないとき（cv::noArray() や None）も nil です。
image.gaussian_blur([5, 5], 0, nil, :reflect)
```

| C++ | RbCV |
|---|---|
| `Point(1, 2)`、`Size(5, 5)`、`Rect(0, 0, 9, 9)` | `[1, 2]`、`[5, 5]`、`[0, 0, 9, 9]`。`Point`、`Size`、`Rect` のオブジェクトも渡せます |
| `Scalar(255, 0, 0)` | `[255, 0, 0]`、または数値 1 つ |
| `Range(1, 5)` | `1...5` |
| `TermCriteria(COUNT + EPS, 30, 0.01)` | `[[:count, :eps], 30, 0.01]` |
| 点のリスト<br>`std::vector<Point2f>`、`np.float32([[0, 0], ...])` | `[[0, 0], [0.5, 1]]`、`Point` の配列、`Contour`、`Mat`（[点の渡し方](#点大きさ四角形)） |
| `cv::filter2D` のカーネルやカメラ行列などの小さな行列 | `[[0, -1, 0], [-1, 5, -1], [0, -1, 0]]`、または `Mat` |
| `std::vector<Mat>` | `Mat` の配列 |
| `flann::KDTreeIndexParams(4)` | `{ algorithm: :kdtree, trees: 4 }` |
| コールバック関数と `void* userdata` | ブロック |

`cv::grabCut` のマスクのように、入力と出力を兼ねる引数は、使わないときも OpenCV では省略できません。RbCV では、キーワードで書けば省略できます。

```ruby
image.grab_cut(rect: [20, 20, 200, 200], iter_count: 1, mode: :init_with_rect).mask
```

引数の名前は、irb の補完で表示されるドキュメントや、`ri RbCV::Mat#grab_cut` で確認できます。

## 定数の代わりのシンボル

OpenCV の定数を渡す引数には、シンボルも渡せます。引数ごとに使えるシンボルは[一覧](symbols.md)（英語）にあります。

```ruby
image.cvt_color(RbCV::COLOR_BGR2GRAY) == image.cvt_color(:bgr2gray) # true

gray.threshold(0, 255, [:binary, :otsu]) # THRESH_BINARY | THRESH_OTSU
image.imencode(".jpg", params: { jpeg_quality: 90 }) # [IMWRITE_JPEG_QUALITY, 90]
```

- シンボルは、定数名から同じ仲間に共通する部分を除いて、小文字にしたものです。`COLOR_BGR2GRAY` は `:bgr2gray`、`FONT_HERSHEY_PLAIN` は `:hershey_plain`、`CHAIN_APPROX_SIMPLE` は `:approx_simple` です。
- シンボルは数字で始められないので、その場合は共通する部分を 1 語残します。`ROTATE_90_CLOCKWISE` は `:rotate_90_clockwise` です。
- `Mat` の型は、`:cv_8uc3` のように名前をすべて書きます。`CV_32F` にあたるのは `:cv_32fc1` です。
- 組み合わせて使うフラグは、配列で渡します。`[4, :fixed_range]` のように数値も混ぜられます。
- `flip` の向きは `:horizontal`、`:vertical`、`:both`、描画の線の太さは `:filled`（塗りつぶし）でも指定できます。
- 画像や動画を保存するときの設定は、ハッシュで渡せます。
- シンボルを使えるのは引数だけで、戻り値は数値です。`image.type == RbCV::CV_8UC3` のように定数と比べてください。
- 知らないシンボルを渡すと `ArgumentError` になり、似た名前の候補が表示されます。

## 戻り値

処理の結果は、すべて戻り値で受け取ります。レシーバーや引数が書き換わるのは、`fill` と `[]=`、それに[描画](#描画)のように OpenCV でも入力を書き換えることになっている処理だけです。

### 結果が 1 つのとき

結果がそのまま返ります。たとえば `image.gaussian_blur([5, 5], 0)` は `Mat` を返します。

### 結果が複数あるとき

すべての結果を持つオブジェクトが 1 つ返ります。項目名は OpenCV の出力引数の名前で、C++ の関数自体の戻り値にも名前を付けています。配列ではないので、`a, b = ...` のようには受け取れません。

```ruby
result = gray.min_max_loc
result.max_val
result.max_loc.x

gray.min_max_loc => { min_val:, max_val: } # 必要なものだけを取り出す

gray.threshold(0, 255, :otsu).value # 大津の方法で決まったしきい値
gray.threshold(0, 255, :otsu).image
```

### 複数のものを検出するとき

OpenCV は、検出結果を 1 行 1 件の行列や、項目ごとに分かれた複数のリストで返します。RbCV では、1 件を 1 つのオブジェクトにまとめた配列になります。何も見つからなければ空の配列です（Python では `None` になることがよくあります）。

```ruby
gray.hough_circles(:gradient, 1, 20, param2: 30).each do |circle|
  image.circle(circle.center, circle.radius.round, [0, 255, 0])
end

gray.canny(50, 150).hough_lines_p(1, Math::PI / 180, 50).each do |line|
  image.line(line.pt1, line.pt2, [0, 0, 255])
end
```

ただし、マーカーやコードの検出結果は、ほかのメソッドにそのまま渡せるように、リストのままにしています。たとえば `Aruco::ArucoDetector#detect_markers` は、`corners`、`ids`、`rejected_img_points` を持つオブジェクトを 1 つ返します。

### 成功したかどうか

OpenCV には、成功したかどうかを `bool` で返す関数があります。RbCV ではこの `bool` を返しません。「見つからなかった」のように普通に起こることなら `nil` を返し、処理に失敗したなら `RbCV::Error` を発生させます。

```ruby
corners = gray.find_chessboard_corners([7, 7])
puts "チェスボードが見つかりません" unless corners
```

## 値や単位が OpenCV と違うもの

次のメソッドは、受け取り方だけでなく、値や単位、データの持ち方も OpenCV と違います。結果を計算に使うコードを移植するときは注意してください。

| メソッド | OpenCV | RbCV |
|---|---|---|
| `convexity_defects` | くぼみの深さは、距離を 256 倍した整数 | `depth` は距離そのもの（単位は画素） |
| `find_ellipses` | 軸の長さは半分の値、角度はラジアン | `box` は `RotatedRect`。軸の長さは全長、角度は度 |
| `XImgProc::EdgeDrawing#detect_ellipses` | 円は半径、楕円は軸の半分の長さ | どちらも `RotatedRect`。円は幅と高さが等しくなります |
| `hough_lines_point_set` | 票数が先頭に入る | ほかの直線検出と同じく、`rho`、`theta`、`votes` を持つ `HoughLine` |
| `connected_components_with_stats` | ラベルの数と、行列の `stats` と `centroids` | `components` の配列。添え字がラベルの番号で、OpenCV と同じく先頭は背景です |
| `FaceDetectorYN#detect` | 1 つの顔につき 15 個の数値 | `DetectedFace`。顔を囲む四角形の座標は整数に丸めています |
| `find_contours` | 点のリスト | `Contour` の配列 |
| `mean`、`sum`、`trace` | いつも 4 個の数値 | チャンネルと同じ数の配列。`gray.mean` なら `[89.3]` |
| `mean_std_dev` | 行列 | `mean` と `stddev` は、チャンネルと同じ数の配列 |
| `clip_line` | 引数を書き換え、`bool` を返す | 切り取った線分。画像の範囲にかからなければ `nil` |

## Mat

```ruby
black = RbCV::Mat.new(480, 640, :cv_8uc3) # 行数、列数、型。中身は 0 になります
matrix = RbCV::Mat.from_array([[1.0, 2.0], [3.0, 4.0]], :cv_64fc1)
matrix.to_a
matrix.shape   # [行数, 列数]。NumPy と違い、チャンネル数は含みません
black.channels
```

| C++ や NumPy | RbCV |
|---|---|
| `Mat::zeros(rows, cols, type)` | `RbCV::Mat.new(rows, cols, type)` |
| `Mat::eye(3, 3, CV_64F)` | `RbCV::Mat.new(3, 3, :cv_64fc1).set_identity` |
| `Mat(rows, cols, type, Scalar(255, 0, 0))` | `RbCV::Mat.new(rows, cols, type, [255, 0, 0])` |
| `img.at<Vec3b>(y, x)`、`img[y, x]` | `image[x, y]`。**x が先です。** チャンネルごとの値が配列で返ります |
| `img.at<Vec3b>(y, x) = Vec3b(0, 0, 255)`、`img[y, x] = (0, 0, 255)` | `image[x, y] = [0, 0, 255]` |
| `img(Rect(x, y, w, h))`、`img[y:y+h, x:x+w]` | `image.crop(x, y, w, h)`、`image.crop(rect)`。**結果はコピーです** |
| `img = 0`、`img.setTo(color)` | `image.fill(0)`、`image.fill(color)` |
| `img.setTo(color, mask)`、`img[mask > 0] = color` | `image.fill(color, mask)` |
| `a + b`、`a - b`、`a & b`、`a > 10` | `a.add(b)`、`a.subtract(b)`、`a.bitwise_and(b)`、`a.compare(10, :gt)` |
| `a.mul(b)` | `a.multiply(b)` |
| 行列の積 `a * b`、`a @ b` | `a.gemm(b, 1, nil, 0)` |
| `a.t()`、`a.inv()` | `a.transpose`、`a.invert.matrix` |
| `src.convertTo(dst, CV_32F, 1 / 255.0)` | `src.convert_to(:cv_32fc1, 1 / 255.0)`。チャンネル数は変わりません |
| `img.clone()`、`img.copy()` | `image.dup` |
| `img.size()` | `image.size`（`Size`）。`image.width` と `image.height` もあります |
| `img.data`、`img.tobytes()` | `image.to_binary`。逆の変換は `RbCV::Mat.from_binary(data, rows, cols, type)` |

- `+` などの演算子はありません。上限を超えた値がどうなるのか、`*` が行列の積なのかが、式を見ただけでは分からないためです。
- 別々の `Mat` が画素を共有することはありません。C++ や NumPy と違い、`crop` で切り抜いた画像に描き込んでも、元の画像は変わりません。
- たくさんの画素を 1 つずつ書き換えると時間がかかります。マスクを使うか、配列や文字列から `Mat` を作ってください。
- `==` は、2 つの `Mat` の形、型、値がすべて同じかどうかを返します。画素ごとに比べるときは `compare` を使います。
- `b = a` と書いても、画像はコピーされません。Ruby のほかのオブジェクトと同じく、どちらも同じ `Mat` を指します。

## 色と数値

色は、OpenCV と同じく青、緑、赤の順です。

**計算では、数値を 1 つだけ渡すと、すべてのチャンネルに適用されます。** C++ の `cv::add(image, 10, dst)` と同じです。一方、C++ の `cv::Scalar(10)` や `image + 10` は、最初のチャンネルにしか効きません。

```ruby
image.add(10)          # すべてのチャンネルに足す
image.add([10, 0, 0])  # 青だけに足す
image.in_range([0, 0, 200], [50, 50, 255])
```

`fill`、`[]=`、`Mat.new` の色も同じです。数値を 1 つだけ渡すか、チャンネルと同じ数だけ渡します。

```ruby
image.fill([255, 0, 0])             # 画像全体
image.fill(0, mask: image.in_range([200, 0, 0], [255, 50, 50]))
image[10, 20] = [0, 0, 255]         # 1 画素。x、y の順
```

描画では、数値 1 つは OpenCV と同じく `Scalar(数値)` として扱われます。たとえば `image.circle([9, 9], 5, 255)` は青い円になります。

## 点・大きさ・四角形

点や四角形は、次のクラスのオブジェクトで返ります。

- `RbCV::Point`（`x`、`y`）、`Point3`
- `Size`（`width`、`height`）
- `Rect`（`x`、`y`、`width`、`height`）、`RotatedRect`
- `LineSegment`（`pt1`、`pt2`）
- `TermCriteria`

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

`Contour` は、座標が整数の点の集まりです。`Enumerable` なので `map` などが使え、面積などの図形の計算もできます。

```ruby
contour = RbCV::Contour.new([[0, 0], [40, 0], [40, 30]])
contour.area
contour.map(&:x)
contour.min_area_rect.angle
```

座標が整数でない点は、1 行に 1 点を入れた `Mat` で表します。点の配列からは `Mat.from_points` で作り、`Mat#points` で点の配列に戻せます。

```ruby
corners = gray.good_features_to_track(10, 0.01, 5).points # [Point, ...]
RbCV::Mat.from_points([[0.5, 1.5], [2.5, 3.5]])
```

引数には、点の配列をそのまま渡せます。描画を除いて、座標が整数か小数かを気にする必要はありません。

```ruby
corners = RbCV::Contour.new([[30, 30], [30, 190], [190, 190], [190, 30]])
matrix = corners.get_perspective_transform([[0, 0], [0, 99], [99, 99], [99, 0]])
image.warp_perspective(matrix, [100, 100])
```

ただし、`Mat` を渡したときは型を変換しません。`CV_32F` が必要なところに整数の `Mat` を渡すと、OpenCV と同じくエラーになります。

## 描画

描画のメソッドは、レシーバーの画像に直接描き込み、その画像自身を返します。そのため、続けて呼び出せます。元の画像を残したいときは、コピーに描いてください。

```ruby
marked = image.dup.circle([50, 50], 20, [0, 0, 255]).put_text("here", [10, 20], :hershey_plain, 1, [255, 255, 255])
```

画素の座標は整数です。小数を渡すと小数点以下が切り捨てられるので、`image.circle(point.round, radius.round, color)` のように `round` で丸めてください。`polylines` のように点のリストを渡すメソッドでは、小数があると `ArgumentError` になります。

## クラス

```ruby
clahe = RbCV::CLAHE.new(2.0, [8, 8])
clahe.clip_limit = 3
clahe.apply(gray)

orb = RbCV::ORB.new(nfeatures: 500)
found = orb.detect_and_compute(gray, nil)
found.keypoints
found.descriptors
```

- `new` の引数は、OpenCV でオブジェクトを作る関数（`createCLAHE` など）と同じです。
- `VideoCapture`、`VideoWriter`、`FileStorage` は、`new` した時点で開いています。ブロック付きの `open` を使うと、ブロックの終わりで自動的に閉じます。
- `VideoCapture` は `Enumerable` で、`each` などでフレームを順に取り出せます。`read` は次のフレームを返し、動画の終わりでは `nil` を返します。
- `VideoCapture` には `width`、`height`、`fps`、`frame_count` があります。そのほかの情報は、OpenCV と同じく `get` で取得します。
- `VideoWriter` には `<<` でフレームを書き込めます。`FileNode` も `Enumerable` です。
- ほとんどのオブジェクトは `dup` でコピーできません。コピーできるのは、`SimpleBlobDetector::Params` のように設定だけを持つものと、`DescriptorMatcher` です。`cv::DescriptorMatcher::clone(true)` にあたるのは `matcher.copy(true)` です。
- `file["name"].value` は、`FileStorage` の項目を、中身に応じて数値、文字列、`Mat`、配列、ハッシュのどれかで返します。項目がなければ `nil` です。

```ruby
RbCV::FileStorage.open("camera.yml", :write) { |file| file.write("matrix", matrix) }
RbCV::FileStorage.open("camera.yml", :read) { |file| file["matrix"].mat }
```

## 例外

| 例外 | 発生するとき |
|---|---|
| `RbCV::Error` | OpenCV で `cv::Exception` が発生したとき。ファイルを読み書きできない、動画を開けない、方程式に解がないなど、処理に失敗したとき |
| `TypeError` | 引数のクラスが違うとき |
| `ArgumentError` | 引数が足りないとき、知らない引数を渡したとき、OpenCV がクラッシュするような値を渡したとき |
| `IndexError` | `image[x, y]` が画像の外を指しているとき |
| `FrozenError` | `freeze` した `Mat` に描き込もうとしたとき |

- `RbCV::Mat.imread` は、ファイルがないときや画像として読めないときに例外を発生させます。OpenCV のように空の画像は返しません。
- OpenCV に渡すと、クラッシュする、処理が終わらない、メモリを壊すと分かっている引数は、渡す前に拒否します。

## スレッド

- `Mat` を書き換えないメソッドは、GVL を解放して実行します。その間も、ほかの Ruby のスレッドは動き続けます。別のスレッドが使っている `Mat` には描き込まないでください。
- `ORB` や `VideoCapture` などのオブジェクトを 2 つのスレッドから同時に使うと、`RbCV::Error` になります。スレッドごとに作ってください。

## 対応していない機能

- C++ でしか意味のない機能。テンプレート、`Mat::ptr`、イテレーター、行列の式、アルゴリズムやレイヤーを自作するためのクラスなど。
- `UMat` や CUDA など、GPU を直接扱う機能。ただし、OpenCV が内部で OpenCL を使うことはあります（`RbCV::OCL` で確認できます）。
- C++ の型が違うだけのオーバーロードと、OpenCV 5.1 では必ずクラッシュする一部の関数。
- Tesseract による文字認識と、text モジュールの OCR デコーダー。ニューラルネットワークによる文字認識には `DNN::TextRecognitionModel` を使えます。
- お使いの OpenCV に組み込まれていない追加モジュール。使えるモジュールは `RbCV::CONTRIB_MODULES` で確認できます。
- GUI なしでビルドされた OpenCV でのウィンドウ表示。`imshow` などは `RbCV::Error` になります。
