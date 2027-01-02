# はじめる

RbCV をインストールして、画像からエッジ（輪郭線）を取り出してみます。

## 1. OpenCV と gem のインストール

Ruby 3.3 以降と、C++17 に対応したコンパイラーが必要です。macOS では Homebrew を使って次のようにインストールします。

```sh
brew install opencv
gem install rbcv
```

Linux では先に OpenCV 5 をソースコードからビルドします。手順は[インストール](/ja/guide/installation)のページで説明しています。

gem のインストール中に C++ のコードをコンパイルするため、数分かかります。インストールが終わったら、次のコマンドで動作を確認します。

```sh
ruby -r rbcv -e 'puts RbCV.version_string'
```

OpenCV のバージョンが表示されれば成功です。

## 2. 画像の処理

[balls.png](/images/balls.png){target="_blank"} を保存し、同じフォルダーに次の内容で `edges.rb` を作ります。画像は手元にあるものを使ってもかまいません。

```ruby
require "rbcv"

image = RbCV::Mat.imread("balls.png")
gray = image.cvt_color(:bgr2gray)
edges = gray.gaussian_blur([5, 5], 0).canny(50, 150)
edges.imwrite("edges.png")
```

次のコマンドで実行すると、結果が `edges.png` に保存されます。

```sh
ruby edges.rb
```

<Figures :items="[
  ['balls.png', 'balls.png'],
  ['edges.png', 'edges.png'],
]" />

## プログラムの説明

- `RbCV::Mat` は画像などの行列を表すクラスです。`Mat.imread` はファイルから画像を読み込みます。
- `cvt_color` は色の形式を変換します。`:bgr2gray` は OpenCV の定数 `COLOR_BGR2GRAY` を表すシンボルです。シンボルの代わりに定数も使えます。
- `cvt_color`、`gaussian_blur`、`canny` はどれも新しい `Mat` を返すので、メソッドを続けて呼び出せます。元の `image` は変わりません。
- `[5, 5]` はぼかす範囲の大きさ、`50` と `150` は `canny` のしきい値です。しきい値を下げると、見つかるエッジが増えます。

## メソッドの調べ方

メソッドの引数は `ri RbCV::Mat#gaussian_blur` のようなコマンドや irb の補完で確認できます。メソッドの働きは [OpenCV のドキュメント](https://docs.opencv.org/5.x/)で説明されています。

OpenCV での名前が分かっているときは、対応表を検索してください。対応表は[主要モジュール](https://github.com/Doiyun/rbcv/blob/main/docs/opencv-names.md)と [opencv_contrib](https://github.com/Doiyun/rbcv/blob/main/docs/opencv-names-contrib.md) に分かれています。

## 次に読むページ

- [使用例](/ja/examples/): よくある処理のプログラムと、処理前後の画像
- [知っておくと役立つこと](/ja/guide/notes): 色、座標、メモリー、スレッド
- [OpenCV との違い](https://github.com/Doiyun/rbcv/blob/main/docs/from-opencv.ja.md): Python や C++ の OpenCV を使ったことがある人向けのガイド
