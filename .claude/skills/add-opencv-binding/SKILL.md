---
name: add-opencv-binding
description: rbcv に OpenCV の関数・クラス・定数を追加するときの手順。「〜を追加して」「VideoWriter に対応して」「DNN を使えるようにして」など、公開 API を増やす依頼で使う。
---

# OpenCV の機能を追加する

1. **宣言を確認する。** `$(pkg-config --variable=includedir opencv5)/opencv2` のヘッダーで、5 系での宣言と所属モジュールを見る。記憶や 4 系の資料に頼らない（輪郭の計測は 5 系で imgproc から geometry に移った）。

2. **モジュールが足りなければ増やす。** 次の 3 か所をそろえ、OpenCV をビルドし直す（約 7 分、バックグラウンドで）。
   - `bin/build-opencv` の `BUILD_LIST`
   - `ext/rbcv/extconf.rb` の `modules`
   - 外部ライブラリーが要るなら、README と `.github/workflows/main.yml` の apt パッケージ

3. **実装する。** `ext/rbcv/rbcv.cpp` に関数を書き、`Init_rbcv` で登録する。注意点は `.claude/rules/extension.md`、API の形は `CLAUDE.md` に従う。Ruby で書いたほうが短ければ `lib/rbcv.rb` に書く。

4. **一緒に更新する。**
   - `sig/rbcv.rbs`: メソッドと定数
   - `test/`: 正常系は画素や座標の値まで確かめる。異常系は例外の種類を確かめる
   - `test/fuzz.rb` の `ARGS`: 引数の作り方。`Mat` と `Contour` のメソッドは、漏れていると実行時にエラーになる。それ以外のクラスは対象外なので、テストで補う
   - `CHANGELOG.md`。代表的な機能なら README の例も

5. **確認する。**
   ```sh
   git add -A   # gemspec が git ls-files を使うため
   bundle exec rake
   rbs -I sig validate
   bundle exec ruby -Ilib test/fuzz.rb
   ```
   fuzz で落ちたら、表示された呼び出しをそのまま再現テストにしてから直す。
   README に例を足したら、その例も実際に動かす。`extconf.rb` や gemspec を変えたら、空の `GEM_HOME` に `gem install` して読み込めるか確かめる。
