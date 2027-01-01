---
paths:
  - "lib/**"
  - "sig/**"
  - "ext/rbcv/rbcv.cpp"
  - "bin/generate-bindings"
  - "README.md"
  - "examples/**"
---

# Ruby らしい API のルール

生成できることと、Ruby として使いやすいことは別。関数が増えたり変わったりしたら、`sig/generated.rbs` の差分を利用者の目で読む。

## 確かめ方

1. 使う側のコードを先に書く。1 つの呼び出しではなく、「読む → 探す → 結果を次に渡す → 描く」のような一続きで書き、実際に動かす。
2. 書いたコードに次のものがあれば、API を直せないか考える。
   - 使わない戻り値を `_` で捨てている
   - あるメソッドの戻り値を、変換しないと次のメソッドに渡せない（`detect_multi_scale` の四角形を `Facemark#fit` に渡せなかった）
   - 添え字の番号の意味を、OpenCV の資料で調べないと分からない
   - C++ や Python には普通の方法があるのに、Ruby では回り道になる（型の変換の `convert_to` がなかった）
3. 直し方が 1 つに決まらないとき、または今の書き方が動かなくなるときは、前後のコード例を並べて利用者に確かめる。

## 決め方

- 名前: `get_` は付けない（引数があっても）。例外は `get_affine_transform` と `get_perspective_transform` で、外すと点を動かす `perspective_transform` と同じ名前になる。引数が 2 つ以上の `set_` は残す。1 つの値の設定は `xxx=`、真偽は `xxx?`、変換は `to_xxx`。同じ意味の標準ライブラリーの名前があれば使う（`each`、`<<`、`open`、`close`、`dup`、`==`）。
- 繰り返せるものは `Enumerable` にする。ブロックがなければ `Enumerator` を返す。
- 後始末が要るものは、ブロック付きの `open` を用意する。
- 戻り値の項目には名前を付ける。順番や添え字に意味を持たせた配列で返さない。配列は、同じ種類のものの並び（輪郭の一覧、画素の値、色、`shape`）にだけ使う。
- 同じ長さの一覧がいくつか返るときは、1 件を 1 つのオブジェクトにした配列にする（`Detection` が `class_id`、`confidence`、`rect` を持つ）。ただし、一覧や `Mat` のまま次のメソッドに渡すもの（`detect_markers` の `corners` と `ids`、`detect_and_compute`）は分けない。
- 使い道のない戻り値（いつも同じ数、配列の長さと同じ数）は返さない。
- 例外は Ruby の使い分けに従う。型の違いは `TypeError`、値の誤りは `ArgumentError`、OpenCV の失敗は `RbCV::Error`。メッセージには、何を渡せばよいかを書く。
- 受け取る形は、返す形とそろえる。`InputArray` は宣言から本当の型が分からない。C++ の実装を読み、四角形や点の配列だけが正しいなら `TYPE_OF` で指定する。
- 便利なメソッドを Ruby で足すときも、元の OpenCV のメソッドは残す。OpenCV の資料がそのまま使えることも、使いやすさのうち。
- 引数の順番と省略時の値は OpenCV と同じにする（`CLAUDE.md`）。長い引数はキーワードで書けるので、並べ替えない。
- 同じ種類のものは同じ形にする。1 つだけ直さず、`sig/generated.rbs` で仲間を探し、`bin/generate-bindings` の規則で直す。

## 今の形

今のコードの説明で、変更できない決定ではない。

- 加工は新しい `Mat` を返す。描画は自身を書き換えて `self` を返す（`FontFace` を使う `put_text` だけは、次の文字の位置を返す）。
- 戻り値と出力が複数あれば、メソッドの名前から作ったクラスのオブジェクトで返す（`Mat#min_max_loc` は `Mat::MinMaxLocResult`）。項目名は OpenCV の出力の名前。C++ の関数の戻り値には名前がないので、`bin/generate-bindings` の `RESULT_NAMES` で付ける（ないと生成が止まる）。分かりにくい名前（`dst` など）と、不要な値（`None`）もここで指定する。
- 1 件ずつのオブジェクトにするものは `FOUND_ITEMS`、1 つの戻り値を分けるものは `SPLIT_RESULTS`、列ごとに意味の違う `Mat` を分けるものは `SPLIT_OUTPUTS`。同じ長さになることを C++ の実装で確かめてから足す。
- 同じ名前で項目の違うオーバーロードは 1 つのクラスになり、ない項目は `nil`。
- `Data` には `to_ary` を付けない（`x, y = point` は使えない）。分けるときは `=> { x:, y: }` か `*point` を使う。
- イベント（トラックバーなど）はブロックで受け取る。ブロックの例外は、`wait_key` など、ブロックを呼び出したメソッドから送出する。
- FLANN の設定は Hash（`{ algorithm: :kdtree, trees: 4 }`）。知らない名前は `ArgumentError`。
- C++ の `operator()` は `apply`。`Mat` の演算子（`+` など）は作らない。飽和するか、行列の積かが、書き方から分からないため。
- OpenCV の `detail` 名前空間は `RbCV::Detail`。
- 座標は常に x, y の順。点は `Point`、大きさは `Size`、四角形は `Rect` で返し、引数では `[x, y]`、`[幅, 高さ]`、`[x, y, 幅, 高さ]` も受け取る。描画の座標は整数なので `round` を使う。色は BGR 順の数値の配列か、数値 1 つ。`fill`、`[]=`、`Mat.new` の色は、数値 1 つなら全チャンネル、配列ならチャンネルと同じ数を求める。描画は OpenCV と同じ `Scalar`（数値 1 つは最初のチャンネルだけ）。
- 整数の点の集まりは `Contour`、それ以外は `Mat`。
- `nil` や `false` で失敗を表さない（`VideoCapture#read` の `nil` は動画の終わり）。検出するメソッドは、見つからなければ `nil` か空の結果を返す。
- `Mat#==` は、形、型、画素の値がすべて同じかを返す。
- クラスのオブジェクトは、同時に 2 つのスレッドから使うと `RbCV::Error`。`dup` できるのは値だけのクラス（`SimpleBlobDetector::Params` など）。
- 引数は、位置でもキーワードでも渡せる。
- 定数を渡す引数は、シンボルも受け取る。列挙型の引数と、省略時の値が定数の引数は自動で決まる。ただの `int` は `SYMBOLS_BY_NAME`（引数の名前）か `SYMBOLS_BY_ARGUMENT`（関数と引数）に足す。列挙型になっていない定数の集まりは `SYMBOL_LISTS`、組み合わせられるものは `SYMBOL_FLAGS`。関数を足したら、`sig/generated.rbs` に `Integer` のまま残った引数がないかを見る。戻り値は数値のまま。
- 点の配列は、`POINT_ARGUMENTS` の引数なら小数の点、`MATRIX_ARGUMENTS` なら行列、`PIXEL_ARGUMENTS` なら整数の点だけとして読む。どれでもない引数では、整数だけの配列は `CV_32S`、小数があれば `CV_32F` になる。`Mat` は変換しない。
- 入力と出力を兼ねる引数のうち、なくても動くものは `OPTIONAL_INOUT` に足す。空で動くことを実行して確かめる。
- `Scalar` を返すものは、チャンネルの数だけの配列にする（`put_channels`）。
- 引数の名前は `docs/api`（`ri`、irb、rubydoc.info 用。実行されない）に出る。`Method#parameters` は `[[:rest]]` のまま。C++ で書いたメソッドを足したら、`docs/api/handwritten.rb` にも書く。

## 改良の候補

今はない。見つけたら、進める前に利用者に確かめる。0.1.0 を公開したので、今の書き方が動かなくなる変更は 2 番目の番号を上げる版に入れ、`CHANGELOG.md` に直し方も書く。
