# RbCV

OpenCV 5 の Ruby バインディング（gem 名 `rbcv`、モジュール名 `RbCV`）。Rice で書いた C++ 拡張 1 ファイルが本体。

## コマンド

```sh
export PKG_CONFIG_PATH="$HOME/.local/opencv5/lib/pkgconfig"  # opencv5.pc の場所。未設定だとビルドできない
bin/setup                                      # 依存 gem のインストール
bundle exec rake                               # clobber + ビルド + テスト + RuboCop（約 30 秒）
bundle exec rake compile                       # ビルドだけ
bundle exec ruby -Itest test/test_mat.rb       # 1 ファイルだけテスト（先に compile）
bundle exec ruby -Ilib test/fuzz.rb            # 不正な引数で落ちないかの確認（約 30 秒）
rbs -I sig validate                            # 型定義の検証
JOBS=8 bin/build-opencv ~/.local/opencv5       # OpenCV のビルド（約 7 分）
```

クラウドのセッションでは、SessionStart フックの `bin/cloud-setup` が OpenCV を `/usr/local` に入れるので、`PKG_CONFIG_PATH` は不要。
`bin/build-opencv` を変えたブランチには、ビルド済みの OpenCV がまだない。CI が作る（PR を開くか main に push）まで、`bin/build-opencv /usr/local && ldconfig` でビルドする。

## 構成

- `ext/rbcv/rbcv.cpp`: バインディング本体
- `ext/rbcv/extconf.rb`: pkg-config で `opencv5` を探す。リンクするモジュールは `modules` に列挙
- `lib/rbcv.rb`: Ruby で書いたほうが短い部分（`Enumerable`、ブロック付き `open` など）
- `sig/rbcv.rbs`: 公開 API の一覧を兼ねた型定義
- `bin/build-opencv`: 必要なモジュールだけをビルドする
- `bin/install-opencv`: CI が GitHub の Release に置いたビルド済みの OpenCV を入れる（Ubuntu 24.04 用）
- `docs/full-api-plan.md`: 全 API 対応の調査結果と計画

## 決まりごと

- OpenCV の全 API への対応を目指す。
- 機能はクラスのインスタンスのメソッドとして呼び出す（`image.gaussian_blur(5)`、`contour.area`）。`RbCV.gaussian_blur(image, ...)` のように、対象を引数に渡すモジュール関数は作らない。
- 追加モジュール（opencv_contrib）も実装する。C++ 専用の機能（テンプレートなど）は不要。
- 対応は OpenCV 5 だけ。4 系との互換コードは入れない。Ubuntu の `libopencv-dev` は 4 系なので使えない。
- 雛形は `bundle gem` の標準に従う。
- 作者名は `DoiYu1025`。
- gemspec は `git ls-files` でファイルを集める。新しいファイルは `git add` してから gem をビルドする。

## 現在の API の形

今のコードがこうなっているという説明で、変更できない決定ではない。

- 加工は新しい `Mat` を返す。描画は自身を書き換えて `self` を返す。
- 座標は常に x, y の順。点は `[x, y]`、色は BGR 順の数値の配列か、数値 1 つ。
- OpenCV の失敗は `RbCV::Error`。`nil` や `false` で失敗を表さない（`VideoCapture#read` の `nil` は動画の終わり）。
- 省略できる引数は、位置でもキーワードでも渡せる（Rice の `Arg` が両方に対応する）。

メソッドの追加には `add-opencv-binding` スキルを使う。
