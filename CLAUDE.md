# RbCV

OpenCV 5 の Ruby バインディング（gem 名 `rbcv`、モジュール名 `RbCV`）。C++ 拡張が本体で、OpenCV の関数と定数の大部分はヘッダーから自動生成する。

## コマンド

```sh
export PKG_CONFIG_PATH="$HOME/.local/opencv5/lib/pkgconfig"  # opencv5.pc の場所。未設定だとビルドできない
bin/setup                                      # 依存 gem のインストール
bundle exec rake                               # clobber + ビルド + テスト + 型定義の検証 + RuboCop（約 30 秒）
bundle exec rake compile                       # ビルドだけ
bundle exec rake compile -- --without-contrib  # 追加モジュールなしでビルドする
bundle exec ruby -Itest test/test_mat.rb       # 1 ファイルだけテスト（先に compile）
bundle exec ruby -Ilib test/fuzz.rb            # 不正な引数で落ちないかの確認（約 30 秒）。FUZZ_ONLY='^DNN' で絞れる。FUZZ_SEED=1 で毎回同じ呼び出しになる（PR の CI はこれ。毎回違うものは週 1 回の fuzz.yml）
bundle exec rake rbs                           # 型定義の検証だけ
bin/check-gem                                  # gem を空の場所に入れて動かす（約 1 分）。gem に入れ忘れたファイルを見つける
bin/generate-bindings                          # 生成ファイルの作り直し（Python 3 が必要。利用者には不要）
JOBS=8 bin/build-opencv ~/.local/opencv5       # OpenCV のビルド（約 10 分）
```

CI は Ubuntu 24.04（`bin/build-opencv` の OpenCV）と、macOS（Apple シリコン、Homebrew の OpenCV）で動く。Ubuntu では、追加モジュールなしのテストと fuzz も動かす。macOS だけの失敗の調べ方は `.claude/rules/extension.md` にある。
クラウドのセッションでは、SessionStart フックの `bin/cloud-setup` が OpenCV を `/usr/local` に入れるので、`PKG_CONFIG_PATH` は不要。
`bin/build-opencv` を変えたブランチには、ビルド済みの OpenCV がまだない。CI が作る（PR を開くか main に push）まで、`bin/build-opencv /usr/local && ldconfig` でビルドする。

## 構成

- `bin/generate-bindings`: ヘッダーから下のファイルを作る。contrib を含む OpenCV で実行する。メソッドの置き場所、例外にする戻り値などの個別の指定は、この先頭にまとめてある
  - `ext/rbcv/generated.cpp`（本体）、`ext/rbcv/generated_contrib.cpp`（追加モジュール）、`ext/rbcv/generated.hpp`、`sig/generated.rbs`、`test/fuzz_signatures.rb`、`docs/opencv-names.md` と `docs/opencv-names-contrib.md`（OpenCV の名前との対応表）、`docs/symbols.md`（定数の代わりのシンボルの一覧）、`site/data/methods.json` と `site/data/symbols.json`（サイトの検索ページが読むデータ）、`docs/api/rbcv.rb` と `docs/api/rbcv_contrib.rb`（`ri` と irb に引数の名前を出すためのファイル。実行されない）（どれも手で編集しない）
- `ext/rbcv/rbcv.hpp`: 共通部品（`Mat` と `Contour`、クラスの入れ物、型の変換、引数の読み取り、GVL）
- `ext/rbcv/checks.hpp`: OpenCV が落ちる引数を拒否する検査。追加モジュールの分は `checks_contrib.hpp`、学習済みモデルなどのファイルの分は `checks_models.hpp`
- `ext/rbcv/rbcv.cpp`: 手書きの部分（`Mat` の生成と画素、初期化）。生成したものと同じ `method<fn>` と `Args` で書く（Rice の `define_method` は `GC.compact` の後に壊れる）
- `ext/rbcv/extconf.rb`: pkg-config で `opencv5` を探す。リンクするモジュールは `modules` に列挙。追加モジュールは `contrib` に列挙し、OpenCV にあるものだけを使う
- `lib/rbcv.rb`: Ruby で書いたほうが短い部分（`Enumerable`、ブロック付き `open` など）。`Point`、`Rect`、`KeyPoint` などの `Data` は `lib/rbcv/types.rb`
- `sig/rbcv.rbs`: 手書きの部分の型定義
- `bin/build-opencv`: 必要なモジュールだけをビルドする
- `bin/install-opencv`: CI が GitHub の Release に置いたビルド済みの OpenCV を入れる（Ubuntu 24.04 用）
- `test/fuzz_usual.rb`、`test/fuzz_usual_contrib.rb`: 正しく動く呼び出しの一覧。fuzz が引数を崩して使い、テストも入力の生成に使う
- `docs/api/handwritten.rb`: 手書きの C++ のメソッドの説明。`docs/api` は gem に入る
- `site/`: 利用者向けの文書サイト（VitePress、英語と日本語）。`main` に入ると `.github/workflows/site.yml` が https://doiyun.github.io/rbcv/ に公開する。gem には入らない。`cd site && npm ci && npm run dev` で見られる
  - `site/from-opencv/`: OpenCV との違いを説明するガイド。日本語版は `site/ja/from-opencv/` で、直訳せず自然な日本語で書く。`test/test_docs.rb` が両方の例をページごとに動かす。`docs/from-opencv.md` と `docs/from-opencv.ja.md` は、公開済みの gem の README からリンクされているので、サイトへの案内だけを残してある
  - `site/reference/`: メソッドとシンボルの検索ページ。画面は `site/.vitepress/theme/MethodSearch.vue` と `SymbolSearch.vue`
  - ページの画像は `bundle exec ruby -Ilib site/images.rb` が作る。題材を描き、ページに載せた Ruby のコードを動かす。画像を書き出すページを足したら、`SiteImages::PAGES` にも足す
  - `test/test_site.rb` が、コードを動かした結果と載せた画像、英語と日本語のコードが同じことを確かめる。Python と C++ のコードは CI では動かないので、変えたら手元で動かして、Ruby と同じ結果になるのを確かめる
- `examples/`: そのまま動くサンプルプログラム。一覧と、画像の入手先、OpenCV の公式サンプルとの対応は `examples/README.md`。画像は入れず、公式のものを案内する。`test/test_examples.rb` が描いた画像で全部を動かす。gem に入る
- `docs/releasing.md`: RubyGems.org への公開の手順
- `docs/full-api-plan.md`: 全 API 対応の調査結果と計画

## 決まりごと

- OpenCV の全 API への対応を目指す。
- Ruby の一般的な書き方に沿う。下の形は原則で、合わないものは Ruby で一般的なほうを選ぶ。C++ の宣言をそのまま写しただけで終わりにしない。
  - 対象があるものは、インスタンスのメソッドにする（`image.gaussian_blur([5, 5], 0)`、`contour.area`）。`RbCV.gaussian_blur(image, ...)` のような関数は作らない。
  - 対等な複数の `Mat` を受け取るものと、`Mat` を作るものは、`Mat` のクラスメソッドにする（`Mat.merge([b, g, r])`）。
  - 対象がないものは、`RbCV` のモジュール関数にする（`RbCV.tick_count`、`RbCV.num_threads = 4`）。
  - OpenCV のクラスは同じ名前のクラスにする。`createXxx` と `create` は `new`、`getXi` / `setXi` は `xi` / `xi=`（引数が 2 つ以上の `set_xi` は残す）、`isOpened` と `release` は `open?` と `close` にする。
- OpenCV の関数の引数は、出力を除いて OpenCV と同じ順番と省略時の値にする。
- 複数の値は、配列ではなく名前の付いたオブジェクト（`Data`）で返す。点は `Point`、大きさは `Size`、四角形は `Rect`。見つけたものの一覧は、1 件を 1 つのオブジェクトにした配列にする。引数では配列（`[x, y]`）も受け取る。
- OpenCV の失敗は `RbCV::Error`。OpenCV が落ちる、終わらない引数は、渡す前に拒否する。
- 生成した C++ をリポジトリと gem に含め、利用者に Python を求めない。
- 追加モジュール（opencv_contrib）も実装する。C++ 専用の機能（テンプレートなど）は不要。
  - 利用者には必須にしない。gem のインストール時に見つかったモジュールの分だけを作る（`RbCV::CONTRIB_MODULES`）。
  - 特許とライセンスは OpenCV の管理に従う。OpenCV が既定で組み込むものは入れる。疑わしいと感じても自分で判断して外さず、OpenCV での扱いを調べて `docs/full-api-plan.md` に書く。
  - `OPENCV_ENABLE_NONFREE` の機能は OpenCV の仕組みに従う。メソッドは常に作り、OpenCV が無効なら `RbCV::Error` になる。既定と CI のビルドは無効のまま（`RbCV::NONFREE`）。
- 対応は OpenCV 5.1 以降だけ（5.0 にはないヘッダーを使う。`extconf.rb` が確かめる）。4 系との互換コードは入れない。Ubuntu の `libopencv-dev` は 4 系なので使えない。
- 雛形は `bundle gem` の標準に従う。
- 作者名は `Doiyun`（GitHub と RubyGems.org のアカウントも同じ）。
- gemspec は `git ls-files` でファイルを集める。新しいファイルは `git add` してから gem をビルドする。

## 進め方

- API を増やす、変えるときは、Ruby らしく使えるかを毎回確かめる。確かめ方、今の API の形、改良の候補は `.claude/rules/ruby-api.md` にある。
- メソッドの追加には `add-opencv-binding` スキルを使う。
- コミットの前に `bundle exec rake` を最後まで通し、RuboCop の指摘が 0 件なのを見てから push する。
- 利用者から見える変更は `CHANGELOG.md` に書く。OpenCV と使い方や値が違うものは `site/from-opencv/` と日本語版にも書き、書いた内容は動かして確かめる。README の例は、書いたとおりに動かして確かめる。
- 調べた結果、直さなかったものとその理由、確かめていないことは `docs/full-api-plan.md` に書く。数は、実行した出力から写す。
- 結果が正しいかは、公式の Python 版（PyPI の `opencv-contrib-python-headless`、同じバージョン）に同じ入力を渡して比べる。学習済みのモデルが要る機能は、実物のモデルでも試す。大きいモデルや人物の写真はリポジトリに入れない。
- 判断を頼むときは、選択肢ごとに、利用者のコードがどう変わるか、何が起きるかを具体的に書く。名前だけを並べない。
