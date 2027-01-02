# クラス、例外、スレッド

例の `gray` はグレースケール画像です。

## オブジェクトを作る

```ruby
clahe = RbCV::CLAHE.new(2.0, [8, 8])
clahe.clip_limit = 3
clahe.apply(gray)

orb = RbCV::ORB.new(nfeatures: 500)
found = orb.detect_and_compute(gray, nil)
found.keypoints
found.descriptors
```

`new` の引数は OpenCV でオブジェクトを作る関数（`createCLAHE` など）と同じです。

ほとんどのオブジェクトは `dup` でコピーできません。コピーできるのは、`SimpleBlobDetector::Params` のように設定だけを持つものと、`DescriptorMatcher` です。`cv::DescriptorMatcher::clone(true)` にあたるのは `matcher.copy(true)` です。

## 動画

`VideoCapture` と `VideoWriter` は `new` した時点で開いています。ブロック付きの `open` を使うと、ブロックの終わりで自動的に閉じます。

| 内容 | Python の OpenCV | RbCV |
|---|---|---|
| フレームを順に取り出す | `read` を繰り返す | `VideoCapture` は `Enumerable` なので、`each` などを使う |
| 次のフレームを取り出す | `read` が `bool` とフレームを返す | `read` が次のフレームを返し、動画の終わりでは `nil` を返す |
| 動画の情報 | `get(cv.CAP_PROP_FRAME_WIDTH)` など | `width`、`height`、`fps`、`frame_count`。そのほかは OpenCV と同じく `get` で取得する |
| フレームを書き込む | `writer.write(frame)` | `writer << frame` |

## FileStorage

`FileStorage` も `new` した時点で開いていて、ブロック付きの `open` で自動的に閉じます。

```ruby
matrix = RbCV::Mat.new(3, 3, :cv_64fc1).set_identity
RbCV::FileStorage.open("camera.yml", :write) { |file| file.write("matrix", matrix) }
RbCV::FileStorage.open("camera.yml", :read) { |file| file["matrix"].mat }
```

`file["name"].value` は `FileStorage` の項目を、中身に応じて数値、文字列、`Mat`、配列、ハッシュのどれかで返します。項目がなければ `nil` です。`FileNode` も `Enumerable` です。

## 例外

| 例外 | 発生するとき |
|---|---|
| `RbCV::Error` | OpenCV で `cv::Exception` が発生したとき。ファイルを読み書きできない、動画を開けない、方程式に解がないなど、処理に失敗したとき |
| `TypeError` | 引数のクラスが違うとき |
| `ArgumentError` | 引数が足りないとき、知らない引数を渡したとき、OpenCV がクラッシュするような値を渡したとき |
| `IndexError` | `image[x, y]` が画像の外を指しているとき |
| `FrozenError` | `freeze` した `Mat` に描き込もうとしたとき |

- `RbCV::Mat.imread` は、ファイルがないときや画像として読めないときに例外を発生させます。OpenCV のように空の画像は返しません。
- OpenCV に渡すと、クラッシュする、処理が終わらない、メモリーを壊すと分かっている引数は、渡す前に拒否します。

## スレッド

- `Mat` を書き換えないメソッドは GVL を解放して実行します。その間もほかの Ruby のスレッドは動き続けます。別のスレッドが使っている `Mat` には描き込まないでください。
- `ORB` や `VideoCapture` などのオブジェクトを 2 つのスレッドから同時に使うと、`RbCV::Error` が発生します。スレッドごとに作ってください。
