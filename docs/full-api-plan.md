# 全 API 対応の計画

OpenCV 5 の全 API を、ヘッダーからの自動生成で実装するための引き継ぎ資料。2026-12-31 時点。

## 決まっていること

- OpenCV の全 API への対応を目指す。対応は OpenCV 5 だけ。
- 追加モジュール（opencv_contrib）も実装する。C++ 専用の機能（テンプレートなど）は不要。
- 機能はクラスのインスタンスのメソッドとして呼び出す。対象を引数に渡すモジュール関数は作らない。

## 調べて分かったこと（5.1.0）

- OpenCV のソースにある `modules/python/src2/hdr_parser.py` で、公式の Python 版と同じ範囲の宣言を取り出せる。
- `preprocessor_definitions` に次を渡さないと、解析に失敗するヘッダーがある:
  `CV_VERSION_MAJOR=5, CV_VERSION_MINOR=1, OPENCV_ABI_COMPATIBILITY=500, CV_NEON=0, CV_VSX=0, TBB_INTERFACE_VERSION=0, EIGEN_WORLD_VERSION=3, EIGEN_MAJOR_VERSION=3, EIGEN_MINOR_VERSION=3, __OPENCV_TRACE=0`。
  `core/utils/logger.hpp` は、これでも失敗する。
- 本体の関数とメソッドは約 1,770 個、クラスは約 140 個。`hal`、`cuda`、`detail`、`opencl` などのヘッダーは除いた数。

| 種類 | 個数 | 例 |
|---|---|---|
| クラスのメソッド | 約 1,170 | `cv.VideoCapture.read` |
| 最初の引数が `Mat` | 約 360 | `cv.GaussianBlur` |
| 最初の引数が `Mat` の配列 | 34 | `cv.merge` |
| `create〜` | 16 | `cv.createCLAHE` |
| その他 | 約 190 | `cv.getTickFrequency` |

- パーサーは `InputArray` をすべて `Mat` として返す。輪郭や点の集まりを受け取る関数（`contourArea` など）も `Mat` に見えるので、`Contour` のメソッドにするものは個別に指定する必要がある。
- core、imgproc、geometry、imgcodecs の関数 334 個で試作し、303 個を生成できた。残りは特殊な型（`UsacParams`、`Animation`、`FontFace`、`Moments`、`Ptr` など）を使う。
- 生成コードのコンパイルは 303 個で 4.9 秒、約 315KB。手書きの Rice のコードは 46 個で 13.5 秒、約 530KB（同じ PC、`-O2`）。生成コードはコンパイルしただけで、リンクと実行は未確認。

## 試作の方式

Rice のテンプレートを関数ごとに展開せず、Ruby の C API を使う。1 関数を次の形で生成した。

1. 引数を C++ の変数として宣言する。初期値はヘッダーの省略時の値をそのまま使う。
2. 共通関数で位置引数とキーワード引数を読み、`get(VALUE, T&)` の多重定義で変換する。
3. GVL を解放して OpenCV を呼ぶ。
4. 戻り値と出力引数（パーサーの `/O` と `/IO`）を `put(T)` の多重定義で変換して返す。

例外、GVL、GC の注意点は `.claude/rules/extension.md` と同じ。

## 段階

順番は提案で、ユーザーの指示があれば変える。

1. **土台と関数**: 自動生成の仕組みと共通部品（型の変換、例外、GVL、GC）を作り、core、imgproc、geometry、imgcodecs の関数を Ruby から呼べるようにする
2. **クラス**: `VideoWriter`、`CLAHE`、特徴点など
3. **残りのモジュール**: dnn、objdetect、video、calib、stereo、photo など
4. **特殊な型**: ここまでで生成できなかったもの
5. **追加モジュール**: opencv_contrib

各段階の進め方:

- 始める前に `bundle exec rake` が通ることを確かめ、計画をユーザーに見せる。下の「未決定」に関わるものは、そこで確認する。
- どのクラスのメソッドにするか決められない関数は、勝手に決めずに一覧で見せる。
- `bundle exec rake`、`rbs -I sig validate`、`test/fuzz.rb` を通してから PR を作る。
- 終わったら、この文書に結果と次の段階への引き継ぎを書く。

## 未決定（提案）

- 生成した C++ を gem に含め、利用者に Python を求めない。
- `getXi` / `setXi` は `xi` / `xi=`、`createCLAHE` は `CLAHE.new` にする。
- 今ある手書きのメソッドは使い方を変えない。
