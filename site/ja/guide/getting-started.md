# はじめる

RbCV をインストールして、画像から輪郭線を取り出してみます。

## 1. OpenCV と gem を入れる

Ruby 3.3 以降と、C++17 に対応したコンパイラーが必要です。macOS では Homebrew を使います。

```sh
brew install opencv
gem install rbcv
```

Linux では先に OpenCV 5 をソースコードからビルドします。手順は[インストール](/ja/guide/installation)にあります。

gem はインストール時にコンパイルするので、数分かかります。終わったら、動くことを確かめます。

```sh
ruby -r rbcv -e 'puts RbCV.version_string'
```

OpenCV のバージョンが表示されれば成功です。

## 2. 画像を処理する

[balls.png](/images/balls.png){target="_blank"} を保存します。手元の画像でもかまいません。同じフォルダーに、次の内容で `edges.rb` を作ります。

```ruby
require "rbcv"

image = RbCV::Mat.imread("balls.png")
gray = image.cvt_color(:bgr2gray)
edges = gray.gaussian_blur([5, 5], 0).canny(50, 150)
edges.imwrite("edges.png")
```

実行します。

```sh
ruby edges.rb
```

<Figures :items="[
  ['balls.png', 'balls.png'],
  ['edges.png', 'edges.png'],
]" />

## プログラムの説明

- `RbCV::Mat` は画像などの行列を表すクラスです。`Mat.imread` でファイルから読み込みます。
- `cvt_color` は色の形式を変換します。`:bgr2gray` は OpenCV の定数 `COLOR_BGR2GRAY` のことで、定数のままでも書けます。
- どのメソッドも新しい `Mat` を返すので、続けて呼び出せます。元の `image` は変わりません。
- `[5, 5]` はぼかす範囲の大きさ、`50` と `150` は `canny` のしきい値です。しきい値を下げると、見つかる輪郭線が増えます。

## メソッドを調べる

引数は `ri RbCV::Mat#gaussian_blur` や irb の補完で確かめられます。メソッドの働きは [OpenCV のドキュメント](https://docs.opencv.org/5.x/)に書かれています。

OpenCV での名前が分かっているときは、[主要モジュール](https://github.com/Doiyun/rbcv/blob/main/docs/opencv-names.md)か [opencv_contrib](https://github.com/Doiyun/rbcv/blob/main/docs/opencv-names-contrib.md) の対応表で検索してください。

## 次に読むページ

- [使用例](/ja/examples/): よくある処理のプログラムと、処理の前後の画像
- [知っておくと役立つこと](/ja/guide/notes): 色、座標、メモリー、スレッド
- [OpenCV から移る人へ](https://github.com/Doiyun/rbcv/blob/main/docs/from-opencv.ja.md): Python や C++ の OpenCV との違い
