# Mat と色

例の `image` は BGR のカラー画像です。

::: warning 間違えやすいところ
- `image[x, y]` は x が先です。Python や C++ の `img[y, x]` とは逆です。
- `crop` の結果はコピーです。切り抜いた画像に描き込んでも、元の画像は変わりません。
- `Mat` では `+` などの演算子を使えません。
:::

## Mat を作る

```ruby
black = RbCV::Mat.new(480, 640, :cv_8uc3) # 行数、列数、型。中身は 0 になります
matrix = RbCV::Mat.from_array([[1.0, 2.0], [3.0, 4.0]], :cv_64fc1)
matrix.to_a
matrix.shape   # [行数, 列数]。NumPy と違い、チャンネル数は含みません
black.channels
```

| C++ | RbCV |
|---|---|
| `Mat::zeros(rows, cols, type)` | `RbCV::Mat.new(rows, cols, type)` |
| `Mat(rows, cols, type, Scalar(255, 0, 0))` | `RbCV::Mat.new(rows, cols, type, [255, 0, 0])` |
| `Mat::eye(3, 3, CV_64F)` | `RbCV::Mat.new(3, 3, :cv_64fc1).set_identity` |

## 画素と範囲

| C++ | Python | RbCV |
|---|---|---|
| `img.at<Vec3b>(y, x)` | `img[y, x]` | `image[x, y]`（チャンネルごとの値の配列） |
| `img.at<Vec3b>(y, x) = Vec3b(0, 0, 255)` | `img[y, x] = (0, 0, 255)` | `image[x, y] = [0, 0, 255]` |
| `img(Rect(x, y, w, h))` | `img[y:y+h, x:x+w]` | `image.crop(x, y, w, h)` か `image.crop(rect)` |
| `img = 0`、`img.setTo(color)` | `img[:] = color` | `image.fill(0)`、`image.fill(color)` |
| `img.setTo(color, mask)` | `img[mask > 0] = color` | `image.fill(color, mask)` |

たくさんの画素を 1 つずつ書き換えると時間がかかります。マスクを使うか、配列や文字列から `Mat` を作ってください。

## 計算

| 計算 | C++ | RbCV |
|---|---|---|
| 足し算と引き算 | `a + b`、`a - b` | `a.add(b)`、`a.subtract(b)` |
| 要素ごとの掛け算 | `a.mul(b)` | `a.multiply(b)` |
| 行列の積 | `a * b`（Python では `a @ b`） | `a.gemm(b, 1, nil, 0)` |
| ビットごとの論理積 | `a & b` | `a.bitwise_and(b)` |
| 要素ごとの比較 | `a > 10` | `a.compare(10, :gt)` |
| 転置と逆行列 | `a.t()`、`a.inv()` | `a.transpose`、`a.invert.matrix` |

演算子がないのは、上限を超えた値がどうなるのか、`*` が行列の積なのかが式を見ただけでは分からないためです。

`==` は 2 つの `Mat` の形、型、値がすべて同じかどうかを返します。画素ごとに比べるときは `compare` を使います。

## 変換とコピー

| 内容 | C++ | RbCV |
|---|---|---|
| 型の変換 | `src.convertTo(dst, CV_32F, 1 / 255.0)` | `src.convert_to(:cv_32fc1, 1 / 255.0)`（チャンネル数は変わらない） |
| コピー | `img.clone()`（Python では `img.copy()`） | `image.dup` |
| 大きさ | `img.size()` | `image.size`、`image.width`、`image.height` |
| バイナリデータ | `img.data`（Python では `img.tobytes()`） | `image.to_binary`。逆の変換は `RbCV::Mat.from_binary(data, rows, cols, type)` |

別々の `Mat` が画素を共有することはありません。ただし、`b = a` と書いても画像はコピーされません。Ruby のほかのオブジェクトと同じく、どちらも同じ `Mat` を指します。

## 色と数値

色は OpenCV と同じく青、緑、赤の順です。

計算で数値を 1 つだけ渡すと、すべてのチャンネルに適用されます。C++ の `cv::add(image, 10, dst)` と同じです。一方、C++ の `cv::Scalar(10)` や `image + 10` は最初のチャンネルだけに適用されます。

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

描画では、数値 1 つは OpenCV と同じく `Scalar(数値)` として扱われます。たとえば `image.circle([9, 9], 5, 255)` は青い円を描きます。
