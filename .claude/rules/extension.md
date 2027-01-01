---
paths:
  - "ext/**"
---

# C++ 拡張のルール

どれも、実際に起きた不具合か、確認済みの Ruby / OpenCV の挙動に基づく。

## OpenCV の引数チェックを信用しない

- OpenCV 自体が segfault することがある。例: 空の画像に `findContours` の `CHAIN_LINK_RUNS`（4.10）、`Rect` の `x + width` が int を超える切り抜き（5.1）。
- `CV_DbgAssert` の検査は、配布用のビルドでは消える（`Subdiv2D` の辺と頂点の番号）。
- 状態に順番があるクラスは、順番を外すと落ちるか、別のファイルを壊す（`ANNIndex`、`FLANN::Index`、`FileStorage`、`Tracker`、`BackgroundSubtractor`、`Stitcher`）。`Ref` の `state()` に段階を記録して検査する。
- 追加モジュールは、本体よりも検査が少ない。`CHECKS` のキーは名前空間から書く（`ximgproc.dtFilter`）。本体のクラスに追加モジュールの検査を付けるときは、`checks.hpp` で宣言し、`checks_contrib.hpp` で定義する（`check_features`）。
- `read` や `params=` は、後の呼び出しを壊す値も設定できる。設定を使うメソッドの前でも検査する。
- ファイルの中の数も引数と同じく信用しない。OpenCV は、モデルの番号や行列の大きさ（負の値も）を確かめずに使う。読むメソッドには `checks_models.hpp` の検査を付ける。`FileNode` の引数には `check_matrices` が自動で付く。
- ファイルの検査を足したら、壊れたファイルを拒否することと、正しいファイルを読めることの両方を確かめる（`test/test_damaged_files.rb`）。
- 空の `Mat` と、画像の外、または巨大な枠を必ず試す。追跡は枠の数倍の範囲を切り出すので、メモリーも使い尽くす（`check_dnn_tracker`）。
- 範囲は足し算ではなく引き算で比べる（`width > cols - x`）。
- `CHECKS` のキーがどの関数にも合わないと、`bin/generate-bindings` が失敗する。検査は宣言したクラスの名前で付く。派生クラスで宣言し直されたメソッド（`BackgroundSubtractorMOG2.apply`）には、別に付ける。
- OpenCV を落とす引数は `ext/rbcv/checks.hpp` と `bin/generate-bindings` の `CHECKS` で拒否する。原因を OpenCV のソースで確かめてから条件を書く。
- 空の `Mat`、5 チャンネル以上、`CV_32U` などの新しい型も渡される前提で書く。`cv::Scalar` は 4 チャンネルまでなので、`setTo` は 5 チャンネル以上で失敗する。

## macOS

- CI の macOS は、Homebrew の OpenCV（追加モジュールすべて、NONFREE 有効、OpenCL と GUI あり）と clang で動く。
- 手元の Linux でも、かなりの部分を先に確かめられる。`OPENCV_IPP=disabled` で、IPP（ARM にはない）に隠れた OpenCV の欠陥が出る。`clang++ -stdlib=libc++ -fsyntax-only` で、コンパイルの失敗が分かる。
- 戻らない Ruby の関数（`rb_error_frozen_object` など）を `protect` に直接渡さない。clang では `noreturn` が型の一部になり、Rice が扱えない。
- OpenCV が `typeid` で比べる値（FLANN の設定の enum）は、OpenCV の関数に作らせる。macOS では、隠された型はライブラリーごとに別の型になる。
- 小数を整数にすると、範囲外の値と NaN は、x86 ではどれも負の最小値になる。ARM では、大きすぎる値は最大値、NaN は 0 になる。最大値に大きさを足すと負になり、OpenCV の範囲の検査を通る（`find4QuadCornerSubpix`、RLOF）。座標の範囲は、OpenCV に渡す前に調べる。
- `fork` の後は OpenCL を使えない。fuzz は OpenCL を切って走る。

## 速さ

- 要素ごとに `Rice::Object` や `Rice::Array` を作らない。1 つずつ GC に登録するので、ほかの処理の何十倍もかかる。配列は `Items` で読み、`List` で作る（フル HD のカラー画像の `to_a` は、これと `protect` をまとめることで 6.1 秒から 0.2 秒になった）。
- 整数は `put` してから `List` に入れる（`push` は `VALUE` しか受け取らない）。

## GVL

- 重い処理は `without_gvl` で囲む。中で Ruby の API を呼ばない。
- 引数の変換は `without_gvl` の前、`Mat` の生成と戻り値の変換は後で行う。
- Rice の `NoGVL()` ではなく `without_gvl` を使う。`detail::protect` を通すので、`Timeout` や `Thread#kill` でもデストラクターが動く。
- スレッドセーフでない OpenCV のオブジェクト（`cv::VideoCapture` など）は `Ref<T>` で受け取る。使用中フラグを立て、別のスレッドからの使用を `RbCV::Error` にする。別のオブジェクトを抱えるもの（`AffineFeature` など）は、フラグを共有する。
- OpenCV から呼ばれるブロックと IO は `with_gvl` の中で実行する。例外と `throw` は記録し、OpenCV から戻ってから送出する（C++ のフレームを飛び越えさせない）。
- 描画など、渡された `Mat` を書き換える関数は GVL を持ったまま行う。生成コードもこの規則で分かれる。

## メモリ

- `cv::Mat` は必ず `Mat` 構造体で包んで返す。画素のメモリ量を GC に伝えるため。
- `rb_gc_adjust_memory_usage` は数えるだけで GC を起動しない。`Mat` のコンストラクターにある `ruby_xmalloc(1)` は消さない。
- 他の `Mat` とメモリを共有する `Mat` を返さない。`copyTo` か `clone` で複製する。`put(cv::Mat&&)` は共有を見つけて複製する。
- 入力の `Mat` を書き換えない。`convertTo` は、書き込み先が同じ大きさと型なら同じメモリに書く（`m.convertTo(m, ...)` は利用者の画素を変える）。OpenCV にも入力を書き換える関数がある（`seamlessClone` のマスク）ので、`CHECKS` で複製する。fuzz はこれも調べる。

## Rice

- 失敗しうる Ruby の API は `detail::protect` 経由で呼ぶ。直接呼ぶと longjmp が C++ のデストラクターを飛ばす。
- `convert<Mat&>` は型を確認せず、数値やシンボルを渡すと segfault する。`to_mat` を使う。
- `define_method` と `define_singleton_method` を使わない。クラスのアドレスで関数を探すので、`GC.compact` でクラスが動くと呼べなくなる。`rbcv.cpp` の `method<fn>` で登録する。
- 文字列の引数は `std::string` ではなく `Rice::String`、パスは `Object` で受けて `get_path` を通す（`Pathname` に対応し、NUL を拒否する）。
- 自身を書き換えるメソッドは `writable(self)` で取り出す（`frozen` の確認を兼ねる）。
- 例外は `std::invalid_argument` が `ArgumentError`、`std::out_of_range` が `IndexError`、`cv::Exception` が `RbCV::Error` になる。
