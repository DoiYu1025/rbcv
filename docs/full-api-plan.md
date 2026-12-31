# 全 API 対応の計画

OpenCV 5 の全 API を、ヘッダーからの自動生成で実装するための引き継ぎ資料。2026-12-31 時点。

## 決まっていること

- OpenCV の全 API への対応を目指す。対応は OpenCV 5 だけ。
- 追加モジュール（opencv_contrib）も実装する。C++ 専用の機能（テンプレートなど）は不要。
- Ruby の一般的な書き方に沿う。詳しくは `CLAUDE.md` の「決まりごと」。
- 引数は OpenCV と同じ順番にする。手書きだった短い呼び方（`gaussian_blur(5)` など）は残さない。
- 生成した C++ をリポジトリと gem に含め、利用者に Python を求めない。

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

1. **土台と関数**（完了。下の「段階 1 の結果」を参照）: 自動生成の仕組みと共通部品（型の変換、例外、GVL、GC）を作り、core、imgproc、geometry、imgcodecs の関数を Ruby から呼べるようにする
2. **クラス**（完了。下の「段階 2 の結果」を参照）: `VideoWriter`、`CLAHE`、特徴点など
3. **残りのモジュール**（完了。下の「段階 3 の結果」を参照）: dnn、objdetect、video、calib、stereo、photo など
4. **特殊な型**（完了。下の「段階 4 の結果」を参照）: ここまでで生成できなかったもの
5. **追加モジュール**: opencv_contrib

各段階の進め方:

- 始める前に `bundle exec rake` が通ることを確かめ、計画をユーザーに見せる。下の「未決定」に関わるものは、そこで確認する。
- どのクラスのメソッドにするか決められない関数は、勝手に決めずに一覧で見せる。
- `bundle exec rake`、`rbs -I sig validate`、`test/fuzz.rb` を通してから PR を作る。
- 終わったら、この文書に結果と次の段階への引き継ぎを書く。

## 段階 1 の結果

`bin/generate-bindings` で、4 モジュールの関数 344 個（オーバーロード込み）と定数 758 個を生成した。Ruby のメソッドとしては 343 個。

- 名前: `get` / `set` / `is` / `has` / `have` は、引数のないモジュール関数や真偽値を返す関数でだけ外す（`RbCV.tick_count`、`contour.convex?`）。引数を取るものは残す（`Mat.get_structuring_element`）。
- 輪郭用の関数は `Contour` と `Mat` の両方に置いた。整数でない点は `Contour` に入らないため。
- `RotatedRect` は `Data` で作った（`lib/rbcv.rb`）。
- `cv::utils`（OpenCV 自身のテスト用がほとんど）は生成しない。クラスや `cv.Error`、`cv.ocl.Device` などの中の定数も、まだ生成していない。
- fuzz で、OpenCV 5.1.0 が落ちる、または終わらない引数が約 20 種見つかった。`ext/rbcv/checks.hpp` と `CHECKS` で拒否している。`remap` と `warp` 系は Intel IPP に欠陥があるので、呼び出し中だけ IPP を切る。
- SIGABRT は、前の呼び出しが壊したヒープを後の無関係な呼び出しが見つけただけのことが多い。`test/fuzz.rb` は glibc の検査を有効にして、壊した呼び出しで止める。
- fuzz では、約 50 個のメソッドが一度も成功していない（`solve_pnp`、`calc_hist`、`get_perspective_transform` など、形の決まった入力が要るもの）。よく使うものは `test/test_generated.rb` で正しい入力を確かめたが、残りは引数の検査までしか試していない。

段階 4 に回した関数（使う型）:

- `Moments`: `moments`、`HuMoments`
- `UsacParams`: `findHomography`、`solvePnPRansac`、`findFundamentalMat`、`findEssentialMat`、`estimateAffine2D` の、これを受け取るオーバーロード
- `Animation`: `imreadanimation`、`imdecodeanimation`、`imwriteanimation`、`imencodeanimation`
- `FontFace`: `putText`、`getTextSize` の、これを受け取るオーバーロード
- その他: `EMD`（`Ptr<float>`）、`buildMST`（`MSTEdge`）、`reduce`（`ReduceParams`）と `filter2D`（`Filter2DParams`）のオーバーロード

## 段階 2 の結果

段階 1 の 4 モジュールに features と videoio を加え、クラス 27 個とそのメソッドを生成した。`VideoCapture` も手書きから生成に替えた。

- 名前（決定）: `createCLAHE` と `ORB::create` は `CLAHE.new` と `ORB.new`、`getXi` / `setXi` は `xi` / `xi=`、引数のない真偽値は `?`、`isOpened` / `release` は `open?` / `close`。引数を取る `get` は残す（`Subdiv2D#get_vertex`）。
- `KeyPoint` と `DMatch` は `Data`（`lib/rbcv.rb`）。
- 中身は、`cv::Algorithm` の子なら `cv::Algorithm` として、ほかはその型のまま、`Instance` に入れる。`Ref<T>` が型と使用中のスレッドを確かめる（`ext/rbcv/rbcv.hpp`）。
- 親クラスにある同じ名前のメソッドのオーバーロードは、子クラスにも含める。C++ では隠れるが、Ruby の利用者には区別できないため。
- `FileStorage#write` は整数を 64 ビットで受ける。`int` 用のオーバーロードは小数を切り捨てるので作らない（`SKIPPED_OVERLOADS`）。
- `VideoCapture.new(-1)`（カメラの自動選択）は、FFmpeg の部分で落ちるので拒否する。
- `VideoWriter` は幅 7 以下で FFmpeg がメモリを壊すので、幅 8 以上に限る。幅 4〜7 は AVX-512 のある CPU でだけ壊れる。
- `LineSegmentDetector` の `LSD_REFINE_ADV` は、拡大率が 3 以上だと事実上終わらないので 2 までに限る。
- `remap` は、同じ `Mat` を 2 つの地図に渡すと誤った結果になり、落ちることもあるので、片方を複製する。
- `ANNIndex` は、使う順番を外すとメモリやファイルを壊すので、段階を記録して検査する。

後の段階に回したもの:

- 段階 3（dnn が要る）: `ALIKED`、`DISK`、`XFeat`、`LightGlueMatcher`
- 段階 4（特殊な型）: 段階 1 で回したもの、`FlannBasedMatcher.new` の引数（`IndexParams`、`SearchParams`）、`VideoCapture` の `IStreamReader`、`ocl::OpenCLExecutionContext`、`AsyncArray`、`RotatedRect` を 3 点から作るコンストラクター

段階 3 への引き継ぎ:

- モジュールを足す場所は `add-opencv-binding` スキルの 3 にある。`bin/build-opencv` を変えると、CI がビルド済みの OpenCV を作り直す（初回だけ 7 分以上）。
- クラスは、`MODULES` に足せばそのまま生成される見込み。まず `bin/generate-bindings` の最後に出る「Unsupported types」を見る。
- 長く回すと、段階 1 の関数にも落ちる引数がまだ見つかる（この段階でも 4 種を直した）。
- fuzz は、クラスごとに絞って走らせると見つかる数が大きく増える。全体で 5 万回走らせても出なかった欠陥が、絞ると数千回で出た。

## 段階 3 の結果

dnn、objdetect、video、calib、stereo、photo、ptcloud、stitching、highgui を加えた。合計で関数 2,020 個（オーバーロード込み）、クラス 118 個、Ruby のメソッド 1,933 個、定数 1,606 個。

- OpenCV のビルドは 4 並列で約 7 分、`.so` の合計は 63MB から 88MB になった（増えた分の多くは dnn の 17MB）。拡張の `.so` は 8.8MB。
- 名前空間は `RbCV::DNN`、`RbCV::Aruco`、`RbCV::Barcode`、`RbCV::MCC`、`RbCV::CCM`、`RbCV::Segmentation`、`RbCV::SLAM`、`RbCV::Viz3D` のモジュールにした。
- 見つからないことが普通に起こる検出は、`nil`（`Mat#find_chessboard_corners`、`QRCodeDetector#detect`、`CCheckerDetector#best_color_checker`）か、OpenCV と同じ空の結果（`detect_and_decode`、`detect_markers`）を返す。ファイルの読み書きの失敗は `RbCV::Error`。
- 他のオブジェクトを抱えるもの（`DNN::Model` と `DNN::Net`、`CharucoDetector` と `Board`）は、使用中フラグを共有する。
- `bin/build-opencv` の OpenCV には GUI がないので、`imshow` などと `Viz3D` は `RbCV::Error` になる。表示そのものは試していない。
- 学習済みのモデルが要るもの（`FaceDetectorYN`、`TrackerNano`、`TrackerVit`、`ALIKED`、`DISK`、`XFeat`、`LightGlueMatcher`、`DNN::Tokenizer`）は、読み込みの失敗だけを試した。推論の結果は確かめていない。dnn の本体は `test/onnx.rb` で作る小さな ONNX で確かめた。
- `test/fuzz_usual.rb` に正しい呼び出しを約 110 個置き、fuzz がその引数を崩す。段階 1 の「一度も成功していないメソッド」の問題に効き、見つかる欠陥が大きく増えた。
- fuzz は、読むだけのはずの引数が書き換わっていないかも調べるようになった。

OpenCV 5.1.0 の欠陥で、利用者にも関わるもの:

- `removeStatisticalOutliers` と `removeRadiusOutliers` は、点群の幅が 0.25〜0.5 だと終わらない。座標を 2 の累乗倍して呼び、結果を戻している。
- `Octree::createWithResolution` も幅が 0.5 以下だと壊れるので、`ArgumentError` にした（座標を後の検索でも使うため、拡大できない）。`createWithDepth` は、点群を渡すと必ず失敗し、渡さないと半径の検索が動かないので作っていない。点群なしの `createWithResolution` も、検索で落ちるので作っていない。
- `seamlessClone`、`colorChange`、`illuminationChange`、`textureFlattening` は、渡されたマスクを書き換える。複製を渡している。
- `AlignMTB` は、縦か横が 64 くらいより小さい画像で失敗することがある（`max_bits` を下げれば動く）。
- `Tracker` の `update` を `init` の前に、`Stitcher` の `compose_panorama` を `estimate_transform` の前に呼ぶと落ちる。段階を記録して `RbCV::Error` にした。

段階 4 に回したもの:

- 段階 1 と 2 で回したもの
- `Net#forwardAsync`（`AsyncArray`）、`Stitcher#cameras` と `stitching/detail` のクラス（`CameraParams` など）、`flann::Index`
- `Octree` の検索で色も返すオーバーロード。引数が同じで区別できないので、返す形を決める必要がある（`KNNSearch` の色は、OpenCV の欠陥でいつも 0）
- ブロックを受け取る形になる highgui の `createTrackbar` と `setMouseCallback`

## 段階 4 の結果

ここまでで生成できなかった型に対応した。合計で関数 2,314 個（オーバーロード込み）、クラス 157 個、Ruby のメソッド 2,206 個、定数 1,678 個。「Unsupported types」はなくなった。

- 構造体の設定（`UsacParams`、`ReduceParams`、`Filter2DParams`、`Moments` など）は、属性を持つクラスにした。`UsacParams.new(threshold: 2.0, parallel: true)` のように作る。
- FLANN の設定（`IndexParams` と `SearchParams`）は Hash にした。名前と範囲は `set_flann_param` で検査する。
- `Animation` は `Animation.imread`、`Animation.imdecode`、`#imwrite`、`#imencode` で読み書きする。
- `VideoCapture.new` は `read`、`seek`、`pos` のある Ruby のオブジェクトを受け取る。対応は FFmpeg だけ。
- `create_trackbar`、`set_mouse_callback`、`create_button` は手書きで、ブロックを受け取る。GTK3 でビルドした highgui と Xvfb で、値と例外の伝わり方を確かめた（`create_button` は Qt が要るので、失敗だけを確かめた）。`bin/build-opencv` の OpenCV には GUI がないので、CI では失敗だけを試す。
- `stitching/detail` は `RbCV::Detail` にした。ワーパーから合成までを通した結果をテストで確かめている。`operator()` は `apply`。
- `Octree` の色も返す検索は `radius_nn_search_with_colors`。

作っていないもの:

- `Detail.select_random_subset`: 5.1.0 の欠陥で、頼んだ数より多く返す。
- `Octree` の `KNNSearch` で色を返すもの: 5.1.0 の欠陥（opencv#31594）で、色がいつも 0 になる。
- `setOpenGlDrawCallback`: Ruby から OpenGL を呼ぶ方法に依存する。
- `ocl::OpenCLExecutionContext` と、`Detail` のうち自分では作れず固有のメソッドもないクラス（`NoSeamFinder` など。`create_default` では親のクラスとして返る）。

利用者にも関わる制約:

- `Net#forward_async` は、OpenVINO 付きの OpenCV でしか動かない。それ以外では `RbCV::Error`。
- `Detail` のバンドル調整は、`CameraParams#r` が `CV_32FC1` でないと失敗する。
- `DISOpticalFlow#collect_garbage` は、後の `calc` が落ちる欠陥が OpenCV にあるので、同じ設定の新しいオブジェクトに入れ替えている。

前の段階の関数で直したもの:

- 名前の間違いで付いていなかった検査があった（`draw_detected_markers`、`extend_dictionary` など）。今は、どの関数にも合わない `CHECKS` があると生成が失敗する。
- `DescriptorMatcher#radius_match` のマスクの数、`DISOpticalFlow` のパッチの間隔、`fast_nl_means_denoising_multi` の番号で落ちた。`DISOpticalFlow` は、横長の画像を誤って拒否してもいた。

段階 5（opencv_contrib）への引き継ぎ:

- `bin/build-opencv` に `OPENCV_EXTRA_MODULES_PATH` を足し、モジュールを 4 か所に加える（`add-opencv-binding` スキルの手順 3）。Homebrew の `opencv` は contrib を含む。
- contrib のない OpenCV を使う利用者をどうするか（必須にするか、ある分だけ作るか）は未決定。生成した C++ は 1 ファイルなので、分けるなら生成側の変更が要る。
- 拡張の `.so` と OpenCV のビルド時間、`bin/install-opencv` の Release が大きくなる。モジュールごとの大きさを見て、入れるものを決める。
- 特許やライセンスで既定では無効のもの（`OPENCV_ENABLE_NONFREE` の SURF など）と、外部ライブラリーが要るもの（`freetype`、`sfm`、`hdf` など）の扱いも決める必要がある。
- fuzz は、正しい呼び出しが `test/fuzz_usual.rb` にあるものほど欠陥を見つける。新しいクラスには先に足す。
