---
name: add-opencv-binding
description: rbcv に OpenCV の関数・クラス・定数を追加するときの手順。「〜を追加して」「VideoWriter に対応して」「DNN を使えるようにして」など、公開 API を増やす依頼で使う。
---

# OpenCV の機能を追加する

1. **宣言を確認する。** `$(pkg-config --variable=includedir opencv5)/opencv2` のヘッダーで、5 系での宣言と所属モジュールを見る。記憶や 4 系の資料に頼らない（輪郭の計測は 5 系で imgproc から geometry に移った）。

2. **すでに生成されていないか確かめる。** `sig/generated.rbs` を探す。なければ `bin/generate-bindings` を実行し、最後に出る「Unsupported types」を見る。

3. **モジュールが足りなければ増やす。** 次の 4 か所をそろえ、OpenCV をビルドし直す（約 10 分、バックグラウンドで）。
   - `bin/build-opencv` の `BUILD_LIST`
   - `ext/rbcv/extconf.rb` の `modules`
   - `bin/generate-bindings` の `MODULES`
   - 追加モジュールなら、`bin/build-opencv` と `extconf.rb` の `contrib`、`bin/generate-bindings` の `CONTRIB`。特許とライセンスは OpenCV の管理に従う。既定で組み込むものは入れ、`OPENCV_ENABLE_NONFREE` で守るものは同じオプションに従う。気になる点は、OpenCV での扱いと一緒に `docs/full-api-plan.md` に書く
   - 外部ライブラリーが要るなら、README と `bin/install-opencv` の apt パッケージ

4. **使う側のコードを書く。** 前後の処理も含めて、利用者が Ruby で書きたい形を先に決める（`.claude/rules/ruby-api.md`）。生成したままの形と違うなら、`bin/generate-bindings` の指定か `lib/rbcv.rb` で合わせる。

5. **実装する。** 注意点は `.claude/rules/extension.md`、API の形は `.claude/rules/ruby-api.md` に従う。
   - 関数: 生成で作る。足りない型は `TYPES` と `ext/rbcv/rbcv.hpp` の `get` / `put` に足す。置き場所や失敗の扱いは `bin/generate-bindings` の先頭で指定する。`bin/generate-bindings` を実行し、生成されたファイルの差分を見る。戻り値が複数なら `RESULT_NAMES` と `FOUND_ITEMS` で項目に名前を付ける。列ごとに意味の違う `Mat` は `SPLIT_OUTPUTS` で分ける。定数を渡す引数、点や行列の引数、省略できる入出力の引数は、`ruby-api.md` の「今の形」にある表に足す
   - クラス: 生成で作る。作らないもの、`Data` にするもの、`close` するものなどは `bin/generate-bindings` の「Classes」で指定する。`cv::Algorithm` の子は自動で親子関係がつく。準備の呼び出しが要るクラスは `test/fuzz.rb` の `setup` に足す
   - 生成できないもの: `ext/rbcv/rbcv.cpp` に書き、`init` で登録する。Ruby で書いたほうが短ければ `lib/rbcv.rb` に書く。型は `sig/rbcv.rbs`、説明は `docs/api/handwritten.rb`、fuzz の引数は `test/fuzz.rb` の `HANDWRITTEN` に足す

6. **一緒に更新する。**
   - `test/`: 正常系は画素や座標の値まで確かめる。異常系は例外の種類を確かめる
   - `test/fuzz.rb` の `argument`: 新しい型の引数の作り方
   - `CHANGELOG.md`。代表的な機能なら README の例も

7. **確認する。**
   ```sh
   git add -A   # gemspec が git ls-files を使うため
   bundle exec rake
   rbs -I sig validate
   bundle exec ruby -Ilib test/fuzz.rb
   ```
   新しいクラスや関数は、`FUZZ_ONLY='^(Tracker|Kalman)' bundle exec ruby -Ilib test/fuzz.rb 60 4` のように絞って集中して試す（全体の実行では回数が足りない）。`replay` のときも同じ `FUZZ_ONLY` を付ける。
   形の決まった入力が要るものは、`test/fuzz_usual.rb` に正しい呼び出しを足す。ないと引数の検査までしか試されない。
   ヒープの破壊は valgrind で場所を探す。`bundle exec` 経由だと rbenv のシェルだけを調べてしまうので、`ruby` の実体を直接渡す。valgrind は AVX-512 の経路を通らない。
   fuzz で落ちたら、`test/fuzz.rb replay SEED` で単独で再現するか確かめ、`test_dangerous_arguments_raise` に足してから直す。
   新しいソースファイルを足したときは `bundle exec rake clobber` をしてからビルドする（Makefile に載らないため）。
   README に例を足したら、その例も実際に動かす。`extconf.rb` や gemspec を変えたら、空の `GEM_HOME` に `gem install` して読み込めるか確かめる。
   結果の値は、公式の Python 版（`opencv-contrib-python-headless`）に同じ入力を渡して比べる。OpenCV には入力の画像を書き換える関数があり（`text.detectRegions`）、RbCV は複製を渡すので、Python でも複製を渡して比べる。
   学習済みのモデルが要るものは、実物のモデルを読み込んだ状態でも、崩した画像、範囲、設定を渡す。モデルがないと手前で失敗し、落ちる場所まで届かない。モデルは opencv_zoo と、opencv_extra の `testdata/dnn/download_models.py` の配布元にある。
   最後に、4 で書いたコードをそのまま動かす。
