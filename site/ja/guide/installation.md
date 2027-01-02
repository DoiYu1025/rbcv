# インストール

次のものが必要です。

- Ruby 3.3 以降
- C++17 に対応したコンパイラー
- OpenCV 5.1 以降（OpenCV 4 と 5.0 では動きません）

## macOS

```sh
brew install opencv
gem install rbcv
```

## Linux

Ubuntu の `libopencv-dev` のように、ディストリビューションのパッケージはまだ OpenCV 4 です。そのため、OpenCV をソースコードからビルドします。Ubuntu と Debian での手順は次のとおりです。

1. ビルドに必要なものを入れます。

   ```sh
   sudo apt install build-essential cmake curl git pkg-config ruby-dev \
     libavcodec-dev libavformat-dev libavutil-dev libswscale-dev \
     libjpeg-dev libpng-dev libtiff-dev libwebp-dev
   ```

   rbenv や mise などで入れた Ruby を使うなら、`ruby-dev` は要りません。Ubuntu 26.04 の Ruby は 3.3 ですが、Ubuntu 24.04 の Ruby はそれより古いバージョンです。

2. OpenCV をビルドします。4 並列で約 15 分かかり、できあがりは約 130 MB です。並列数は `JOBS` で変えられます。

   ```sh
   git clone https://github.com/Doiyun/rbcv
   JOBS=4 rbcv/bin/build-opencv ~/.local/opencv5
   ```

3. gem を入れます。`PKG_CONFIG_PATH` は OpenCV の場所を教えるための設定で、gem を入れた後は不要です。

   ```sh
   export PKG_CONFIG_PATH="$HOME/.local/opencv5/lib/pkgconfig"
   gem install rbcv
   ```

::: details 省略できるパッケージの役割
FFmpeg のパッケージ（`libav*` と `libswscale-dev`）がないと、読み書きできる動画は Motion JPEG の `.avi` だけになります。画像のパッケージがないときは、OpenCV に付属のライブラリが使われます。
:::

## Bundler を使う場合

```sh
bundle add rbcv
```

Linux では先に手順 3 の `PKG_CONFIG_PATH` を設定してください。

## うまくいかないとき

::: details 「OpenCV 5 was not found by pkg-config」と出る
OpenCV の場所が、その端末に設定されていません。同じ端末で、手順 3 の `PKG_CONFIG_PATH` を設定してください。次のコマンドでバージョンが表示されれば、設定できています。

```sh
pkg-config --modversion opencv5
```

OpenCV を別の場所に入れたときは、`opencv5.pc` というファイルを探し、そのフォルダーを指定してください。
:::

::: details クラスやメソッドが見つからない
opencv_contrib のモジュールのもので、手元の OpenCV に入っていない可能性があります。見つかったモジュールは `RbCV::CONTRIB_MODULES` で確かめられます。
:::

## opencv_contrib

gem はインストール時に [opencv_contrib](https://github.com/opencv/opencv_contrib) の追加モジュールを探し、見つかったものだけを組み込みます。なくても動きます。Homebrew の OpenCV と、`bin/build-opencv` でビルドした OpenCV には入っています。OpenCV を入れ替えたときは、gem も入れ直してください。

追加モジュールをすべて外すには、次のようにします。

```sh
gem install rbcv -- --without-contrib
```

## 特許とライセンス

OpenCV が既定で組み込む機能は、RbCV にも入れています。ただし、OpenCV に入っていても、そのアルゴリズムに特許がないとは限りません。たとえば surface_matching モジュール（`PPFMatch3D`）には、[関係する特許](https://github.com/opencv/opencv_contrib/blob/master/modules/surface_matching/PATENTS.txt)が書かれています。使ってよいかどうかはご自身で確かめてください。RbCV の開発で把握しているものは、[こちら](https://github.com/Doiyun/rbcv/blob/main/docs/full-api-plan.md)にまとめています。

特許があると分かっている機能や、ほかの制限がある機能は、OpenCV の `OPENCV_ENABLE_NONFREE` というオプションを有効にしないと使えません。

- SURF
- BM3D によるノイズ除去
- `TonemapDurand`
- KinectFusion（`Kinfu`、`ColoredKinfu`、`LargeKinfu`）

RbCV にもメソッドはありますが、オプションが無効な OpenCV では `RbCV::Error` になります。有効にするには次のようにビルドします。

```sh
OPENCV_ENABLE_NONFREE=ON rbcv/bin/build-opencv ~/.local/opencv5-nonfree
```

有効かどうかは `RbCV::NONFREE` で分かります。Homebrew の OpenCV では有効です。

::: warning 注意
これらの機能を使う前や、オプションを有効にする前に、目的と国に照らして使ってよいかを確かめてください。RbCV のライセンスはこれらを使う権利を与えるものではありません。
:::
