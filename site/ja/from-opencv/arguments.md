# 引数とシンボル

例の `image` は BGR のカラー画像、`gray` はグレースケール画像です。

## 引数の順番

引数の順番と省略時の値は C++ の関数と同じです。ただし、レシーバーになる画像と、出力を受け取る引数（`dst` など）は渡しません。Python では `dst` などの省略できる出力が途中に入るので、位置がずれることがあります。

```ruby
gray.canny(50, 150)
image.gaussian_blur([5, 5], 0)
```

## キーワード引数

どの引数もキーワードで渡せます。途中の引数を省略したいときに便利です。

```ruby
image.gaussian_blur([5, 5], 0, border_type: :reflect)
image.resize(fx: 0.5, fy: 0.5)
```

`nil` を渡すと省略時の値になります。マスクや行列を使わないとき（`cv::noArray()` や `None`）も `nil` を渡します。

```ruby
image.gaussian_blur([5, 5], 0, nil, :reflect)
```

`cv::grabCut` のマスクのように入力と出力を兼ねる引数は、使わないときも OpenCV では省略できません。RbCV ではキーワードで書けば省略できます。

```ruby
image.grab_cut(rect: [20, 20, 200, 200], iter_count: 1, mode: :init_with_rect).mask
```

引数の名前は[メソッドの検索](/ja/reference/methods)のほか、irb の補完で表示されるドキュメントや `ri RbCV::Mat#grab_cut` で確認できます。

## C++ の型と Ruby の値

| C++ | RbCV |
|---|---|
| `Point(1, 2)` | `[1, 2]` か `Point` |
| `Size(5, 5)` | `[5, 5]` か `Size` |
| `Rect(0, 0, 9, 9)` | `[0, 0, 9, 9]` か `Rect` |
| `Scalar(255, 0, 0)` | `[255, 0, 0]` か数値 1 つ |
| `Range(1, 5)` | `1...5` |
| `TermCriteria(COUNT + EPS, 30, 0.01)` | `[[:count, :eps], 30, 0.01]` |
| `std::vector<Point2f>`（Python では `np.float32([[0, 0], ...])`） | `[[0, 0], [0.5, 1]]`、`Point` の配列、`Contour`、`Mat` のどれか（[点の渡し方](./shapes#点の渡し方)） |
| `cv::filter2D` のカーネルやカメラ行列などの小さな行列 | `[[0, -1, 0], [-1, 5, -1], [0, -1, 0]]` か `Mat` |
| `std::vector<Mat>` | `Mat` の配列 |
| `flann::KDTreeIndexParams(4)` | `{ algorithm: :kdtree, trees: 4 }` |
| コールバック関数と `void* userdata` | ブロック |

## 定数の代わりのシンボル

OpenCV の定数を渡す引数にはシンボルも渡せます。引数ごとに使えるシンボルは[シンボルの検索](/ja/reference/symbols)で調べられます。

```ruby
image.cvt_color(RbCV::COLOR_BGR2GRAY) == image.cvt_color(:bgr2gray) # true

gray.threshold(0, 255, [:binary, :otsu]) # THRESH_BINARY | THRESH_OTSU
image.imencode(".jpg", params: { jpeg_quality: 90 }) # [IMWRITE_JPEG_QUALITY, 90]
```

シンボルは定数名から同じ仲間に共通する部分を除いて小文字にしたものです。

| 定数 | シンボル | 補足 |
|---|---|---|
| `COLOR_BGR2GRAY` | `:bgr2gray` | |
| `FONT_HERSHEY_PLAIN` | `:hershey_plain` | |
| `CHAIN_APPROX_SIMPLE` | `:approx_simple` | |
| `ROTATE_90_CLOCKWISE` | `:rotate_90_clockwise` | シンボルは数字で始められないので、共通する部分を 1 語残す |
| `CV_8UC3` | `:cv_8uc3` | `Mat` の型は名前をすべて書く |
| `CV_32F` | `:cv_32fc1` | |

- 組み合わせて使うフラグは配列で渡します。`[4, :fixed_range]` のように数値も混ぜられます。
- `flip` の向きは `:horizontal`、`:vertical`、`:both` でも指定できます。
- 描画の線の太さには `:filled`（塗りつぶし）も指定できます。
- 画像や動画を保存するときの設定はハッシュで渡せます。
- シンボルを使えるのは引数だけで、戻り値は数値です。`image.type == RbCV::CV_8UC3` のように定数と比べてください。
- 知らないシンボルを渡すと `ArgumentError` が発生し、似た名前の候補が表示されます。
