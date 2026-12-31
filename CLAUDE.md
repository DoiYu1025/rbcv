# RbCV

OpenCV 5 の Ruby バインディング（gem 名 `rbcv`、モジュール名 `RbCV`）。C++ 拡張が本体で、OpenCV の関数と定数の大部分はヘッダーから自動生成する。

## コマンド

```sh
export PKG_CONFIG_PATH="$HOME/.local/opencv5/lib/pkgconfig"  # opencv5.pc の場所。未設定だとビルドできない
bin/setup                                      # 依存 gem のインストール
bundle exec rake                               # clobber + ビルド + テスト + RuboCop（約 30 秒）
bundle exec rake compile                       # ビルドだけ
bundle exec ruby -Itest test/test_mat.rb       # 1 ファイルだけテスト（先に compile）
bundle exec ruby -Ilib test/fuzz.rb            # 不正な引数で落ちないかの確認（約 30 秒）。FUZZ_ONLY='^DNN' で絞れる
rbs -I sig validate                            # 型定義の検証
bin/generate-bindings                          # 生成ファイルの作り直し（Python 3 が必要。利用者には不要）
JOBS=8 bin/build-opencv ~/.local/opencv5       # OpenCV のビルド（約 10 分）
```

CI は Ubuntu 24.04（`bin/build-opencv` の OpenCV）と、macOS（Apple シリコン、Homebrew の OpenCV）で動く。macOS だけの失敗の調べ方は `.claude/rules/extension.md` にある。
クラウドのセッションでは、SessionStart フックの `bin/cloud-setup` が OpenCV を `/usr/local` に入れるので、`PKG_CONFIG_PATH` は不要。
`bin/build-opencv` を変えたブランチには、ビルド済みの OpenCV がまだない。CI が作る（PR を開くか main に push）まで、`bin/build-opencv /usr/local && ldconfig` でビルドする。

## 構成

- `bin/generate-bindings`: ヘッダーから下のファイルを作る。contrib を含む OpenCV で実行する。メソッドの置き場所、例外にする戻り値などの個別の指定は、この先頭にまとめてある
  - `ext/rbcv/generated.cpp`（本体）、`ext/rbcv/generated_contrib.cpp`（追加モジュール）、`ext/rbcv/generated.hpp`、`sig/generated.rbs`、`test/fuzz_signatures.rb`（どれも手で編集しない）
- `ext/rbcv/rbcv.hpp`: 共通部品（`Mat` と `Contour`、クラスの入れ物、型の変換、引数の読み取り、GVL）
- `ext/rbcv/checks.hpp`: OpenCV が落ちる引数を拒否する検査。追加モジュールの分は `checks_contrib.hpp`、学習済みモデルなどのファイルの分は `checks_models.hpp`
- `ext/rbcv/rbcv.cpp`: 手書きの部分（`Mat` の生成と画素、初期化）。生成したものと同じ `method<fn>` と `Args` で書く（Rice の `define_method` は `GC.compact` の後に壊れる）
- `ext/rbcv/extconf.rb`: pkg-config で `opencv5` を探す。リンクするモジュールは `modules` に列挙。追加モジュールは `contrib` に列挙し、OpenCV にあるものだけを使う
- `lib/rbcv.rb`: Ruby で書いたほうが短い部分（`Enumerable`、ブロック付き `open` など）。`KeyPoint` などの `Data` は `lib/rbcv/types.rb`
- `sig/rbcv.rbs`: 手書きの部分の型定義
- `bin/build-opencv`: 必要なモジュールだけをビルドする
- `bin/install-opencv`: CI が GitHub の Release に置いたビルド済みの OpenCV を入れる（Ubuntu 24.04 用）
- `test/fuzz_usual.rb`、`test/fuzz_usual_contrib.rb`: 正しく動く呼び出しの一覧。fuzz が引数を崩して使い、テストも入力の生成に使う
- `docs/full-api-plan.md`: 全 API 対応の調査結果と計画

## 決まりごと

- OpenCV の全 API への対応を目指す。
- Ruby の一般的な書き方に沿う。
  - 対象があるものは、インスタンスのメソッドにする（`image.gaussian_blur([5, 5], 0)`、`contour.area`）。`RbCV.gaussian_blur(image, ...)` のような関数は作らない。
  - 対等な複数の `Mat` を受け取るものと、`Mat` を作るものは、`Mat` のクラスメソッドにする（`Mat.merge([b, g, r])`）。
  - 対象がないものは、`RbCV` のモジュール関数にする（`RbCV.tick_count`、`RbCV.num_threads = 4`）。
  - OpenCV のクラスは同じ名前のクラスにする。`createXxx` と `create` は `new`、`getXi` / `setXi` は `xi` / `xi=`、`isOpened` と `release` は `open?` と `close` にする。
- OpenCV の関数の引数は、出力を除いて OpenCV と同じ順番と省略時の値にする。
- 生成した C++ をリポジトリと gem に含め、利用者に Python を求めない。
- 追加モジュール（opencv_contrib）も実装する。C++ 専用の機能（テンプレートなど）は不要。
  - 利用者には必須にしない。gem のインストール時に見つかったモジュールの分だけを作る（`RbCV::CONTRIB_MODULES`）。
  - 特許とライセンスは OpenCV の管理に従う。OpenCV が既定で組み込むものは入れる。疑わしいと感じても自分で判断して外さず、OpenCV での扱いを調べて `docs/full-api-plan.md` に書く。
  - `OPENCV_ENABLE_NONFREE` の機能は OpenCV の仕組みに従う。メソッドは常に作り、OpenCV が無効なら `RbCV::Error` になる。既定と CI のビルドは無効のまま（`RbCV::NONFREE`）。
- 対応は OpenCV 5 だけ。4 系との互換コードは入れない。Ubuntu の `libopencv-dev` は 4 系なので使えない。
- 雛形は `bundle gem` の標準に従う。
- 作者名は `DoiYu1025`。
- gemspec は `git ls-files` でファイルを集める。新しいファイルは `git add` してから gem をビルドする。

## 現在の API の形

今のコードがこうなっているという説明で、変更できない決定ではない。

- 加工は新しい `Mat` を返す。描画は自身を書き換えて `self` を返す（`FontFace` を使う `put_text` だけは、次の文字の位置を返す）。
- 戻り値と出力が複数あれば、配列で返す（`threshold` は `[値, Mat]`）。
- イベント（トラックバーなど）はブロックで受け取る。ブロックの例外は、`wait_key` など、ブロックを呼び出したメソッドから送出する。
- FLANN の設定は Hash（`{ algorithm: RbCV::FLANN::FLANN_INDEX_KDTREE, trees: 4 }`）。知らない名前は `ArgumentError`。
- C++ の `operator()` は `apply`。OpenCV の `detail` 名前空間は `RbCV::Detail`。
- 座標は常に x, y の順。点は `[x, y]`、大きさは `[幅, 高さ]`、色は BGR 順の数値の配列か、数値 1 つ。
- 整数の点の集まりは `Contour`、それ以外は `Mat`。
- OpenCV の失敗は `RbCV::Error`。`nil` や `false` で失敗を表さない（`VideoCapture#read` の `nil` は動画の終わり）。
- `Mat#==` は、形、型、画素の値がすべて同じかを返す。
- 検出するメソッドは、見つからなければ `nil` か空の結果を返す。
- クラスのオブジェクトは、同時に 2 つのスレッドから使うと `RbCV::Error`。`dup` できるのは値だけのクラス（`SimpleBlobDetector::Params` など）。
- 引数は、位置でもキーワードでも渡せる。

メソッドの追加には `add-opencv-binding` スキルを使う。
