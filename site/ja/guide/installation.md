# インストール

RbCV を使うには、次のものが必要です。

- Ruby 3.3 以降
- C++17 に対応したコンパイラー
- OpenCV 5.1 以降（OpenCV 4 と 5.0 では動きません）

## macOS

```sh
brew install opencv
gem install rbcv
```

## Linux

Ubuntu の `libopencv-dev` など、ディストリビューションのパッケージはまだ OpenCV 4 なので、OpenCV 5 をソースコードからビルドします。Ubuntu と Debian での手順は次のとおりです。

1. ビルドに必要なパッケージをインストールします。

   ```sh
   sudo apt install build-essential cmake curl git pkg-config ruby-dev \
     libavcodec-dev libavformat-dev libavutil-dev libswscale-dev \
     libjpeg-dev libpng-dev libtiff-dev libwebp-dev
   ```

   rbenv や mise などでインストールした Ruby を使う場合、`ruby-dev` は不要です。Ubuntu 26.04 のパッケージの Ruby は 3.3 ですが、Ubuntu 24.04 の Ruby は 3.3 より古いので使えません。

2. OpenCV をビルドします。4 並列で約 15 分かかり、ビルドした OpenCV の容量は約 130 MB です。並列数は環境変数 `JOBS` で変えられます。

   ```sh
   git clone https://github.com/Doiyun/rbcv
   JOBS=4 rbcv/bin/build-opencv ~/.local/opencv5
   ```

3. gem をインストールします。環境変数 `PKG_CONFIG_PATH` にはビルドした OpenCV の場所を指定します。この環境変数が必要なのは、gem をインストールするときだけです。

   ```sh
   export PKG_CONFIG_PATH="$HOME/.local/opencv5/lib/pkgconfig"
   gem install rbcv
   ```

::: details 動画と画像のパッケージを省略した場合
FFmpeg のパッケージ（`libav*` と `libswscale-dev`）をインストールしないと、読み書きできる動画は Motion JPEG の `.avi` だけになります。画像のパッケージをインストールしない場合は、OpenCV に付属するライブラリが使われます。
:::

## Bundler を使う場合

```sh
bundle add rbcv
```

Linux では上の手順 3 と同じように、先に `PKG_CONFIG_PATH` を設定してください。

## うまくいかないとき

::: details 「OpenCV 5 was not found by pkg-config」と表示される
インストールのコマンドを実行したターミナルで、OpenCV の場所が設定されていません。同じターミナルで手順 3 の `PKG_CONFIG_PATH` を設定してください。次のコマンドで OpenCV のバージョンが表示されれば、正しく設定できています。

```sh
pkg-config --modversion opencv5
```

OpenCV を別の場所にインストールした場合は、`opencv5.pc` というファイルを探し、そのファイルがあるフォルダーを `PKG_CONFIG_PATH` に指定してください。
:::

::: details クラスやメソッドが見つからない
そのクラスやメソッドが opencv_contrib のモジュールのもので、手元の OpenCV にそのモジュールが入っていない可能性があります。gem のインストール時に見つかったモジュールは `RbCV::CONTRIB_MODULES` で確認できます。
:::

## opencv_contrib

gem をインストールするときに、OpenCV に [opencv_contrib](https://github.com/opencv/opencv_contrib) の追加モジュールが入っているかどうかを調べ、見つかったものだけを RbCV に組み込みます。追加モジュールがなくても RbCV は動きます。Homebrew の OpenCV と、`bin/build-opencv` でビルドした OpenCV には追加モジュールが入っています。OpenCV を入れ替えたときは、gem もインストールし直してください。

追加モジュールをすべて外してインストールするには、次のようにします。

```sh
gem install rbcv -- --without-contrib
```

## 特許とライセンス

OpenCV が既定で組み込む機能は、RbCV にも組み込んでいます。ただし、OpenCV に入っている機能でも、そのアルゴリズムに特許がないとは限りません。たとえば surface_matching モジュール（`PPFMatch3D`）には、[関係する特許](https://github.com/opencv/opencv_contrib/blob/master/modules/surface_matching/PATENTS.txt)を書いたファイルが付いています。使ってよいかどうかはご自身で確認してください。RbCV の開発で把握している例は、[開発用の資料](https://github.com/Doiyun/rbcv/blob/main/docs/full-api-plan.md)にまとめています。

特許があると分かっている機能や、ほかの制限がある機能は、`OPENCV_ENABLE_NONFREE` というオプションを有効にしてビルドした OpenCV でしか使えません。対象は次の機能です。

- SURF
- BM3D によるノイズ除去
- `TonemapDurand`
- KinectFusion（`Kinfu`、`ColoredKinfu`、`LargeKinfu`）

RbCV にはこれらのメソッドも用意していますが、オプションが無効な OpenCV で呼び出すと `RbCV::Error` が発生します。有効にするには、次のように OpenCV をビルドします。

```sh
OPENCV_ENABLE_NONFREE=ON rbcv/bin/build-opencv ~/.local/opencv5-nonfree
```

オプションが有効かどうかは `RbCV::NONFREE` で確認できます。Homebrew の OpenCV では有効になっています。

::: warning 注意
これらの機能を使う前や、オプションを有効にする前に、自分の目的と国で使ってよいかどうかを確認してください。RbCV のライセンスはこれらの機能を使う権利を与えるものではありません。
:::
