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
5. **追加モジュール**（完了。下の「段階 5 の結果」を参照）: opencv_contrib
6. **安全性と書き方の見直し**（完了。下の「段階 6 の結果」を参照）: 脆弱性の確認と、Ruby らしくない書き方の修正

各段階の進め方:

- 始める前に `bundle exec rake` が通ることを確かめ、計画をユーザーに見せる。下の「未決定」に関わるものは、そこで確認する。
- どのクラスのメソッドにするか決められない関数は、勝手に決めずに一覧で見せる。
- `bundle exec rake`、`rbs -I sig validate`、`test/fuzz.rb` を通してから PR を作る。
- 終わったら、この文書に結果と次の段階への引き継ぎを書く。

## 段階 1 の結果

`bin/generate-bindings` で、4 モジュールの関数 344 個（オーバーロード込み）と定数 758 個を生成した。Ruby のメソッドとしては 343 個。

- 名前: `get` / `set` / `is` / `has` / `have` は、引数のないモジュール関数や真偽値を返す関数でだけ外す（`RbCV.tick_count`、`contour.convex?`）。引数を取るものは残す（`Mat.get_structuring_element`）。→ その後、引数を取る `get` も外した（「戻り値のクラス」を参照）。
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

- 名前（決定）: `createCLAHE` と `ORB::create` は `CLAHE.new` と `ORB.new`、`getXi` / `setXi` は `xi` / `xi=`、引数のない真偽値は `?`、`isOpened` / `release` は `open?` / `close`。引数を取る `get` は残す（`Subdiv2D#get_vertex`）。→ その後、これも外した。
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
- 学習済みのモデルが要るもの（`FaceDetectorYN`、`TrackerNano`、`TrackerVit`、`ALIKED`、`DISK`、`XFeat`、`LightGlueMatcher`、`DNN::Tokenizer`）は、この段階では読み込みの失敗だけを試した（後で「実物のモデルでの確認」で確かめた）。dnn の本体は `test/onnx.rb` で作る小さな ONNX で確かめた。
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

## 段階 5 の結果

opencv_contrib の 31 モジュールを加えた。本体と合わせて関数 4,208 個（オーバーロード込み）、クラス 361 個、Ruby のメソッド 4,051 個、定数 1,917 個。

決めたこと:

- **必須にしない。** `extconf.rb` が OpenCV にあるモジュールを探し、その分だけを作る。`generated_contrib.cpp` は、モジュールごとに `#if defined(RBCV_XXX)` で囲んである。あるものは `RbCV::CONTRIB_MODULES` で分かる。
- **特許とライセンスは OpenCV の管理に従う。** OpenCV が既定で組み込むものは普通の機能として入れ、`OPENCV_ENABLE_NONFREE` で守るものは同じオプションに従う。RbCV の判断で外すことはしない。詳しくは下の「特許とライセンスの管理」。
- **`OPENCV_ENABLE_NONFREE`:** SURF、`bm3d_denoising`、`TonemapDurand`、`KinFu`、`ColoredKinFu`、`LargeKinfu` のメソッドは常に作る。オプションが無効なら OpenCV が失敗し、`RbCV::Error` になる。有効にするには `OPENCV_ENABLE_NONFREE=ON bin/build-opencv PREFIX`。`RbCV::NONFREE` で分かる。CI が配るビルドは無効。Homebrew の OpenCV は有効。

### 特許とライセンスの管理

OpenCV 5.1.0 の管理は次のとおり。

- **ライセンス**: 投稿者は、コードを Apache 2.0 で提供することに同意する（[How_to_contribute](https://github.com/opencv/opencv/wiki/How_to_contribute)）。別の由来のコードは、ファイルの先頭に元のライセンス（BSD など）を残す。Apache 2.0 の特許の許諾は投稿者が持つ特許だけに及び、第三者の特許には及ばない。
- **特許**: 投稿の前に、特許があるかを調べるよう求めている（同じページ）。使用を止めるべきと判断したものは `OPENCV_ENABLE_NONFREE` で守り、既定では無効にする。対象は SURF、BM3D、`TonemapDurand`、KinectFusion の仲間だけ。
- **それ以外**: 既定で組み込む。公式の Python のパッケージ（`opencv-contrib-python-headless` 5.1.0.95、「Non-free algorithms: NO」）にも、下の機能が全て入っていて動くことを確かめた。SURF はこのパッケージでは失敗する（[配布できないため](https://github.com/opencv/opencv-python)）。

段階 5 の初めには、次のものを「疑わしい」として外していた。どれも OpenCV では `OPENCV_ENABLE_NONFREE` の対象ではないので、普通の機能として入れた。

| 対象 | 気になる点 | OpenCV での扱い |
|---|---|---|
| `surface_matching`（`PPFMatch3D`） | MVTec の特許（EP 2385483、US 8830229） | 既定で組み込む。[PATENTS.txt](https://github.com/opencv/opencv_contrib/blob/master/modules/surface_matching/PATENTS.txt) で特許を知らせ、使えるかは利用者が確かめるよう求めている |
| `StructuredEdgeDetection`、`RFFeatureGetter`、`EdgeBoxes` | Microsoft の特許 [US9934577B2](https://patents.google.com/patent/US9934577B2) | 既定で組み込む。ファイルは OpenCV か BSD のライセンス |
| `Mat#detect_text_swt` | Microsoft の特許 [US8917935](https://patents.google.com/patent/US8917935) | 同上 |
| `Legacy`（MOSSE、TLD などの古い追跡） | MOSSE の特許（US 8520956） | 同上 |
| `Mat#xphoto_inpaint` | shift-map の特許 [US8249394](https://patents.google.com/patent/US8249394) | 同上 |
| `VGG`、`BoostDesc` | 学習済みのデータに、個別のライセンスの文書がない | ソースは元の作者の BSD。データは既定で、ビルド中に OpenCV の `opencv_3rdparty` から取得して組み込む |
| `RadialVarianceHash`、`MarrHildrethHash` | GPL の pHash を参照している | [issue 2183](https://github.com/opencv/opencv_contrib/issues/2183) で問われ、管理者は、論文の手法の再実装は GPL の対象ではないと答えた。質問者は納得していない。ファイルは OpenCV のライセンス |
| `HFS` | 元になった研究のコードの条件 | 既定で組み込む。元の作者自身の投稿で、OpenCV のライセンス |
| カスケードのファイル | ファイルごとに条件が書いてある | OpenCV の一部としてインストールされる。gem には含めない |

`bin/build-opencv` は、OpenCV のソースを削らずにビルドし、ライセンスと `PATENTS.txt` を `share/licenses/opencv_contrib` に置く。

OpenCV に入っていることは、第三者の特許を使う許可にはならない。使えるかを確かめるのは利用者で、README にもそう書いた。

### 技術的な理由で入れていないもの

| 対象 | 理由 |
|---|---|
| `text` の `OCRHMMDecoder`、`OCRBeamSearchDecoder` | 文字のない画像で落ち、後者は 2 枚目の画像でも落ちる。dnn の `TextRecognitionModel` で代わりになる |
| `dynafu` | 2 枚目から OpenGL が要り、作る前の領域を使って落ちる |
| `RetinaFastToneMapping` | メモリの外に書く。`Retina#apply_fast_tone_mapping` で同じことができる |
| `face` の `loadTrainingData`、選択的検索の内部の手順、`LSDDetector` の配列版、`BinaryDescriptorMatcher` の登録済みの記述子との照合 | 準備の関数がバインディング用に宣言されていないなど、正しく使う方法がない |
| `dpm`、`superres`、`videostab`、`datasets`、`dnn_objdetect` | バインディング用の宣言がない |
| `cudaXxx`、`cvv`、`hdf`、`freetype`、`sfm`、`ovis`、`viz`、`cannops`、`fastcv`、`alphamat`、`julia`、`matlab`、`cnn_3dobj`、`OCRTesseract` | 外部のライブラリーか専用の機器が要る |

大きさ: OpenCV の `.so` は合計約 105MB（NONFREE の有無ではほぼ変わらない）、拡張の `.so` は 16.5MB（追加モジュールがなければ 10.5MB）。

利用者にも関わる制約:

- `Legacy` の追跡は、初めの画像と同じ大きさの画像だけを受け付ける。`MultiTracker#add` と `upgrade_tracking_api` に渡したものは、そちらからだけ使える。`MultiTracker#update` は、1 つでも見失うと `false` と全ての枠を返す。
- `xphoto_inpaint` のマスクは、`inpaint` と逆で、0 の画素を埋める。
- `PPFMatch3D` の点群は、法線付きの 6 列。軸の 1 つで幅がない点群（座標軸に平行な平面）は、OpenCV が 0 で割るので `ArgumentError`。
- `HFS::HfsSegment#perform_segment_gpu` は、CUDA のない OpenCV では失敗する。
- `StructuredEdgeDetection` は学習済みのモデルが要る。テストでは、手で作った小さなモデルで動くことだけを確かめる。
- `Mat#xphoto_inpaint` の `INPAINT_SHIFTMAP` は、800x600 より大きい画像を縮めて計算し、端のブロックがはみ出すとメモリの外に書く。端を鏡映しで足して呼び、結果を元の大きさに切る。穴のないマスクでは落ちるので、画像の複製を返す。`INPAINT_FSR_BEST` は、小さい穴が多いと 80x60 でも 30 秒ほどかかる。
- `bimef` と `fast_bilateral_solver_filter` は Eigen が要る。`bin/build-opencv` の OpenCV にはないので `RbCV::Error` になる。
- `Kinfu::KinFu#render` は、`update` を 2 回した後は、カメラの姿勢を渡さないと失敗する（OpenCV の欠陥）。`ColoredKinFu` の色の画像は、深度と同じ大きさにする。
- `calc_optical_flow_dense_rlof` は、点が足りないと OpenCV が落ちるので、先に疎な計算をして確かめる。時間は約 2 倍かかる。
- `MSDDetector` の `nms_scale_radius` は 0 だけ、`BRISK` の `index_change` は空だけを受け付ける（OpenCV がメモリの外を読む）。
- `calc_optical_flow_sparse_to_dense` も同じ理由で、先に点を追跡して数を確かめる。
- 疎な RLOF は、点を縦 1 列で渡すと OpenCV が結果を返さないので、1 行に並べ替えて呼ぶ。`use_global_motion_prior`（既定で有効）は、40x30 より小さい画像だと終わらないので `RbCV::Error` にした。
- `TBMR` は、幅と高さが 4 の倍数の画像だけを受け付ける。余りがあると OpenCV がメモリの外に書く。このため `AffineFeature` とも組み合わせられない（`MSDDetector` も同じ）。
- `anisotropic_diffusion` は、白（255, 255, 255）を（254, 255, 255）として扱う。白と黒が隣り合うと、OpenCV が表の外の値を使うため。
- `RICInterpolator` は、`superpixel_nn_cnt`（既定は 150）以上の対応点が要る。

確かめ方:

- `test/test_contrib.rb` は、OpenCV にないモジュールの分を飛ばす。NONFREE は、有効なら結果、無効なら `RbCV::Error` を確かめる。
- NONFREE が有効、無効、追加モジュールなしの 3 種類の OpenCV でビルドとテストを通した。
- `CHECKS` と同じく、`COPIED` も、どの引数にも合わないと生成が失敗する。
- 追加モジュールは検査のない関数が多く、fuzz と valgrind で見つかった欠陥の数は本体より多い。`FUZZ_ONLY='^XImgProc'` のように絞って走らせるのが効く。

## 段階 6 の結果

### 見つけて直した脆弱性

どれも、細工したファイルや普通の操作でプロセスが落ちるもの。攻撃者のコードが動くところまでは確かめていないが、メモリの外に書くものは、その可能性があるものとして扱った。

| 対象 | 起きたこと | 直し方 |
|---|---|---|
| YAML、JSON、XML の行列（`FileNode#mat` と、行列を読むすべてのメソッド） | `cols: -1` と書いた約 100 バイトのファイルで、メモリの外に書く。OpenCV 5 の `Mat::create` は負の大きさを確かめない | 読む前に大きさとデータの数を検査する |
| `ML` のモデル | 木の番号、サポートベクターの番号などを確かめずに使い、メモリの外を読み書きする。終わらないこともある | 種類ごとに中身を検査する |
| `CascadeClassifier` | 木、葉、特徴の番号、4 個以上の長方形、負の幅で落ちる。OpenCV 1 の古い形式も同じ | 同上 |
| `Face` の認識モデル、`QualityBRISQUE`、`Text` の分類器、`XPhoto` の学習型ホワイトバランス | 同上 | 同上 |
| PLY の点群 | ヘッダーに大きな点の数を書くだけで、メモリを使い切る | ファイルの大きさと比べる |
| 手書きのメソッド | `GC.compact`、`GC.auto_compact`、`Process.warmup` の後に、`Mat.new` などが呼べなくなる。Rice の `define_method` がクラスのアドレスで関数を探すため | 生成したメソッドと同じ仕組みで書き直した |
| CI | リポジトリに書き込める権限を、OpenCV をビルドする手順にも渡していた | ビルドと公開のジョブを分け、公開だけに渡す。action とソースは、後から変えられないコミットの番号で指定する |

### 直していないもの

次のファイルは番号を確かめきれないので、信頼できるものだけを使うよう README に書いた。

- `FLANN::Index`、`ANNIndex` の索引: 壊すと約 1% で落ちる。独自のバイナリー形式で、読み込みと検証を分けられない。
- `Face::Facemark`（必要な項目があるかだけを確かめる）、`XImgProc::StructuredEdgeDetection`、`DNN` のモデル。

`VideoCapture.new` に渡した文字列は、URL や GStreamer のパイプラインとしても開かれる。OpenCV の機能なので変えず、README に書いた。画像の大きさの上限も OpenCV の既定（2^30 画素）のまま。

`INPAINT_SHIFTMAP` は、平らな画像などで候補が 60 個に満たないと、OpenCV が配列の 1 つ先（8 バイト）を読む。書き込みはなく、読んだ値も範囲を確かめてから使う。外から候補の数を知る方法がないので、そのままにした。

OpenCV の `ENABLE_BUILD_HARDENING` は、OpenCV の既定に従って無効のまま。

### 確かめ方

- 正しいファイルの一部を壊して読ませた。画像約 4.5 万、動画約 1.3 万、DNN のモデル約 6 万、`FileStorage` 約 3.8 万、直した後の `ML` のモデル約 23 万、点群とメッシュ約 20 万で、落ちたものはない。カスケードと顔のモデルは数千。
- 正しいモデル 43 種類が、保存して読み込んだ後も同じ結果になる。OpenCV に付属するカスケードも、OpenCV が読めるものはすべて読める。
- 検査は既知の形の壊れ方を拒否するもので、すべての攻撃を防ぐ保証はない。見たのは RbCV から届く範囲で、libpng や FFmpeg 自体は対象にしていない。

### Ruby らしい書き方にしたもの

| 前 | 後 |
|---|---|
| `mat.check_chessboard(size)` | `mat.chessboard?(size)` |
| `mat == other` が同じオブジェクトかの比較 | 中身の比較 |
| `mat.inspect` がアドレスだけ | `#<RbCV::Mat 60x80 CV_8UC3>` |
| `clone` が `freeze:` を受け取らず、凍結も引き継がない | Ruby の `clone` と同じ |
| `node.int?` などで型を調べてから読む | `node.value`、`node.each`、`node.children` も使える |
| 型の合わない `node.real`、`node.string`、`node.mat` が 0 や空を返す | `RbCV::Error` |
| 手書きのメソッドは、省略できる引数だけがキーワードになる | すべての引数がキーワードになる |

`Mat` の演算子（`+` など）は作らない。飽和するか、行列の積か要素ごとの積かが、書き方から分からないため。

## macOS の CI

段階 6 の後に加えた。GitHub の `macos-26`（Apple シリコン）で、Homebrew の OpenCV 5.1.0 を使い、Ruby 3.3 と 4.1 のビルドとテストを行う。Homebrew の OpenCV は追加モジュールをすべて含み、NONFREE も有効。

| 見つかったもの | 直し方 |
|---|---|
| clang でコンパイルできない（`noreturn` の関数を Rice が扱えない） | 間に関数を挟む |
| FLANN の設定がすべて `bad_any_cast` になる（隠された enum は、macOS では OpenCV のものと別の型になる） | 値を OpenCV の関数に作らせる |
| 縦に並べた点の `Octree`、`triangle_rasterize` などが失敗する（IPP がないと、OpenCV は同じ行列への転置に失敗する） | 横に並べて渡す |
| `find4_quad_corner_subpix` と `calc_optical_flow_sparse_rlof` が、遠くの点で落ちる（ARM では、整数にした座標が最大値になり、足し算で桁があふれる） | 点の範囲を調べる |

macOS で `test/fuzz.rb` を約 55 万回走らせ、落ちるもの、終わらないもの、入力を書き換えるものを直した。

| OS | 見つかったもの |
|---|---|
| ARM だけ | `detect_text_swt` は、傾きが 0 の輪郭があると終わらない（NaN を整数にすると 0 になり、画像の外に出たと判定されない）。前もって同じ計算をして調べ、`RbCV::Error` にする。x86 では動く |
| すべて | `ft_inpaint` は使える画素がないと終わらない |
| すべて | `SIFT` と `GraphSegmentation` は大きすぎる `sigma`、`SIFT` は 0 の `n_octave_layers` で終わらないか、メモリーを使い尽くす |
| すべて | `approx_poly_dp` と FLANN の索引は、NaN か無限大があると終わらないか、無限に再帰する |
| すべて | 長方形の `x + 幅` が整数の範囲を超えると、OpenCV の範囲の検査を通り抜けて、メモリの外を読む（`compute_bad_pixel_percent` など）。引数を読むところで拒否する |
| すべて | `FacemarkAAM#load_model` は、ファイルがなくても、別のファイルでも成功し、`fit` で落ちる |
| すべて | `qconj` などは空の画像で、`StaticSaliencySpectralResidual` は負の大きさで落ちる |
| すべて | `BinaryDescriptor#detect` は、小さい市松模様など、大きさの割に輪郭が多い画像で、メモリの外に書く。壊れたメモリは、後で無関係なメソッドが落ちる原因になる。OpenCV と同じ手順で輪郭を数え、入りきらなければ `RbCV::Error` にする |
| すべて | `min_enclosing_triangle` は、点がほぼ一直線か、ほぼ 1 か所に集まっていると終わらない |
| すべて | `er_grouping` は画像の外の領域、`StarDetector` は合わない `suppress_nonmax_size`、`TrackerCSRT` は特徴を 1 つも選ばないと、範囲の外を読む |
| すべて | `FastLineDetector#detect` は、`canny_aperture_size` が 0 だと元の画像から線を消す |
| すべて | `find_circles_grid` に渡した検出器の設定を調べていなかった |

`calc_optical_flow_dense_rlof` が 1 回だけ落ちたが、原因は確かめられていない。疎な RLOF を直した後は、そのメソッドだけで約 13 万回呼んでも再現しない。同じプロセスで先に動いた疎な RLOF か `BinaryDescriptor#detect` が、メモリーを壊していた可能性がある。

`Octree#radius_nn_search_with_colors` も Linux で 1 回だけ落ち、同じ原因が疑われるが、そのときの記録がなく確かめられていない。

fuzz は CI の macOS では走らせない（Linux では走らせる）。引数どおりに何十 GB も計算する呼び出し（`KalmanFilter.new(7, 2147483647)` など）が、メモリーを制限できない macOS では時間切れになり、本物の失敗と区別できない。

ウィンドウとトラックバーは、macOS の CI で一時的なスクリプトを走らせて確かめた。Intel の Mac とカメラは確かめていない。

## 実物のモデルでの確認

学習済みのモデルが要る機能に、公開されているモデルと画像を渡し、公式の Python 版（`opencv-contrib-python-headless` 5.1.0.95）と結果を比べた。モデルは opencv_zoo、opencv_extra とその `download_models.py` の配布元、opencv_contrib の `samples` から取得した。大きいのでリポジトリには含めず、CI でも使わない。

同じ入力なら、結果はすべて完全に一致した（Linux の x86_64）。大きい行列は約 4,000 個を抜き出した値と合計で比べた。

| 機能 | 使ったモデル |
|---|---|
| `FaceDetectorYN`、`FaceRecognizerSF` | YuNet（2023mar、int8 版、2026may）、SFace |
| `TrackerVit`、`TrackerNano` | vittrack、NanoTrack V2（動画 25 フレーム） |
| `ALIKED`、`DISK`、`XFeat`、`LightGlueMatcher` | 同名のモデル。`DISK` と `LightGlueMatcher` の組み合わせは、OpenCV のテストの正解 184 組とも一致 |
| `DNN::Tokenizer` | GPT-2、GPT-4、BERT、ALBERT、T5、Gemma 2 と 3、Qwen 2.5、Granite、PaddleOCR-VL（英語、日本語、絵文字、コード） |
| `DNN::ClassificationModel`、`SegmentationModel`、`TextDetectionModelDB`、`TextRecognitionModel` | MobileNetV2、PP-HumanSeg、PP-OCRv3、CRNN |
| `DNN::Net` | YOLOX、NanoDet、MediaPipe の姿勢、DexiNed、RAFT |
| `DNNSuperRes`、`Face::FacemarkLBF`、`Face::FacemarkKazemi`、`WeChatQRCode` | ESPCN、FSRCNN、lbfmodel、face_landmark_model、WeChat の検出と超解像 |
| `StructuredEdgeDetection`、`EdgeBoxes`、`ObjectnessBING`、`QualityBRISQUE`、`Text::ERFilter`、`CascadeClassifier` | OpenCV に付属するもの |

見つかって直したもの:

| 見つかったもの | 直し方 |
|---|---|
| `TextRecognitionModel#recognize` に範囲を渡すと必ず失敗する（Python 版も同じ） | 四角形の配列として渡す |
| `Facemark#fit` に、`detect_multi_scale` が返す四角形の配列を渡せない | 四角形の配列を受け取る |
| 画素の型を変える方法がなく、小数の画像が要る `StructuredEdgeDetection` に渡しにくい | `Mat#convert_to`（C++ の `convertTo`）を加えた |
| `TrackerVit` と `TrackerNano` は、画像の外や巨大な枠で落ちるか、メモリーを使い尽くす | `ArgumentError`。同じ作りの `TrackerDaSiamRPN` も同じ検査をする |
| `FacemarkLBF#fit` は、画像と重ならない顔で落ちる | `ArgumentError` |
| `detect_regions` と `DnnSuperResImpl#upsample` は、空の画像で落ちる | `ArgumentError` |

落ちるものは、本物のモデルを読み込んだ状態で、崩した画像と引数を渡して見つけた。モデルごとの短い時間の確認なので、`test/fuzz.rb` ほど長くは回していない。

利用者にも関わること:

- `LightGlueMatcher` は、既定では `ALIKED` 用。`DISK` には `type: RbCV::LG_DISK` を渡す。渡さないと、失敗せずに空の結果になる。
- `er_grouping` の `ERGROUPING_ORIENTATION_ANY` は、OpenCV がライセンスの問題で計算を取り除いたので、必ず `RbCV::Error` になる。
- `er_grouping` の枠は、Python 版と 1〜2 画素違うことがある。OpenCV の `detectRegions` は画像を書き換え、Python 版ではその画像が次に使われる。RbCV は複製を渡すので、元の画像のまま。

確かめていないもの:

| 対象 | 理由 |
|---|---|
| `TrackerDaSiamRPN`、`TextDetectionModelEAST` | モデルの配布元（Dropbox、Hugging Face）に、この環境からつながらない |
| `FacemarkAAM` | 学習済みのモデルが配布されていない。学習は C++ からしかできない |
| `KeypointsModel`、`DetectionModel`、`TextDetectorCNN`、`XPhoto::LearningBasedWB` のモデルの指定、`BarcodeDetector` の超解像、`MCC` の検出のモデル | 合うモデルで結果を比べていない。前の 2 つは `test/fuzz_usual.rb` の小さな ONNX で動くことだけを確かめた |
| macOS | モデルを使った比較は Linux だけ |

## 戻り値のクラス

配列で返していた複数の値を、名前の付いた `Data` のオブジェクトに変えた（作り方は `.claude/rules/ruby-api.md`）。同時に、引数を取るメソッドからも `get_` を外した。

- 点、大きさ、四角形、終了条件は `Point`、`Point3`、`Size`、`Rect`、`TermCriteria`。`Subdiv2D#edge_list` は `LineSegment` の一覧、`triangle_list` は 3 点の配列の一覧。
- `FaceDetectorYN#detect` は `DetectedFace` の配列。`FaceRecognizerSF#align_crop` は `DetectedFace` も `Mat` も受け取る。OpenCV は列の数を確かめずに読むので、14 列に足りない `Mat` は拒否する。YuNet と SFace の実物のモデルで、両方の渡し方の結果が同じことを確かめた。
- `clip_line`、`estimate_affine3d`、`estimate_translation3d` は、見つからなければ `nil`（前は `false` と意味のない値）。
- 配列のまま残したもの: 画素の値、色（`Scalar`）、`shape`、`Quality` のチャンネルごとの値、`Vec3d` と `Vec4d`（`PPFMatch3D::Pose3D#t` と `q`、`RQDecomp3x3` の角度）、ボクセルの数（`volume_dims`）。同じ種類の数の並びなので。
- 検出の結果でも、`detect_markers`、`detect_board`、バーコードと QR コードの複数検出は、一覧のまま持つ 1 つのオブジェクトにした。`corners` と `ids` をそのまま次のメソッドに渡すことと、`points` が 1 つの `Mat` であることが理由。
- 列ごとに意味の違う `Mat` を返していた検出も、1 件を 1 つのオブジェクトにした（`bin/generate-bindings` の `SPLIT_OUTPUTS`）。公式の Python 版に同じ画像を渡し、値が同じことを確かめた。
  - 両端のある線は `LineSegment`（`hough_lines_p`、`LineSegmentDetector`、`FastLineDetector`、`EdgeDrawing`、`clip_line`、`hough_point_to_line`）。`draw_segments` と `compare_segments` は、検出の結果も `Mat` も受け取る。
  - 直線は `Mat::HoughLine`、円は `Mat::Circle`。`votes` は、`_with_accumulator` の付くものと `hough_lines_point_set` にだけ入り、ほかは `nil`。`hough_lines_point_set` の列は、ほかと違って votes が先頭。
  - 楕円は、描画に渡せる `RotatedRect` にそろえた。`find_ellipses` は軸の半分とラジアン、`EdgeDrawing#detect_ellipses` は軸の半分と度で、`Mat` のときは単位も違った。`find_ellipses` の 5 列目は score、6 列目が角度（ヘッダーの説明は逆）。
  - ほかに `convexity_defects`（`depth` は 256 で割った画素数）、`fit_line`、`GeneralizedHough#detect`、`connected_components_with_stats`（`components` の添え字が `labels` の値。0 は背景）。
- `Mat` のまま残したもの: `compute_correspond_epilines`（係数）、`find_non_zero`、`QRCodeDetector#detect` の四隅など、列の意味が座標や係数だけのもの。
- 数値や色を足す、比べるなどの計算（`add`、`in_range` など 13 個）は、色を `Mat` で渡していたので、縦横が 1〜4 画素のカラー画像では色を画像とみなして形や値が変わった。`absdiff(10)` と `max(10)` は小数の `Mat` を返した。C++ と同じく `Scalar` で渡すようにした（`rbcv.hpp` の `Operand`）。数値 1 つは、`cv::add(image, 10, dst)` と同じく全チャンネルに効く。
- `LineSegmentDetector#compare_segments` は、画像を省略すると必ず失敗していた。省略したら新しい画像に描く。

## 公開前の改良

- **変換の速さ:** フル HD のカラー画像で、`Mat#to_a` は 6.1 秒から 0.2 秒、`Mat.from_array` は 5.8 秒から 0.2 秒になった。要素ごとに `Rice::Object` を作り、GC に登録していたのが原因。結果は前と同じ（型ごとに比べた）。
- **CI:** 追加モジュールなし（`--without-contrib`）のテスト、型定義の検証、Linux での fuzz を加えた。PR では毎回同じ呼び出し（`FUZZ_SEED=1`）、週に 1 回の `fuzz.yml` では毎回違う呼び出しを試す。毎回違うと、変更と関係のない古い不具合で PR が失敗する。
- **`SelectiveSearchSegmentation`:** 画像を入れ替えてもう一度 `process` を呼ぶと、OpenCV は前の画像のヒストグラムを使い、範囲の外を読み書きする。渡された strategy は毎回計算し直させる。`switch_to_...` が作る strategy には手が届かないので、画像を入れ替えたら `ArgumentError` にする。
- **長い fuzz（約 20 分）で見つけたもの:** どれも引数を拒否するようにした。
  - `ML::ANN_MLP#layer_sizes=` は、2^30 以上の数で計算があふれ、確保したメモリの外に書く。落ちるのは後で動く無関係なメソッド（`SelectiveSearchSegmentation#process` など）なので、直前の呼び出しの記録を再生し、1 つずつ減らして見つけた。
  - `Volume#fetch_normals` は、無限大の点で範囲の外を読む（NaN の点は飛ばすが、無限大は座標変換の後で NaN になる）。
  - `pyr_up` は、幅だけが 0 の画像で落ちる。
  - `XFeatures2D::DAISY` は 2 つある。`h` と補間（既定で有効）を一緒に使うと、ヒストグラムの数の代わりに画像の高さを使い、範囲外に書く。正しい結果にもならないので、`interpolation = false` を求める。`q_radius` などを変えても最初の呼び出しの半径を使い続けるので、`compute` のたびに同じ設定の新しいオブジェクトで計算する。
  - `find_circles_grid` は、1x1 の模様で落ちる。円が 2 つ以上の模様だけを受け取る。
  - `Face::BIF.new` は、回転の数だけフィルターを作るので、大きな数では終わらない。1000 までにした。
  - `ShapeContextDistanceExtractor` は、`new` に負の数の区間を渡すと、`compute_distance` が確保したメモリの外に書く。`Face::MACE.new` は、負の大きさだと `salt` が終わらない。

## API の最終確認

公開前に、使う側のコードを一続きで書いて動かし、使いにくい点を直した。形の決まりは `.claude/rules/ruby-api.md` にある。

意図して変えていないもの。

- 戻り値の定数（`Mat#type`、`get` で読む値など）は数値のまま。どの定数の仲間か、宣言から分からないものがある。
- `Method#parameters` は `[[:rest]]` のまま。オーバーロードが複数あるメソッドは、1 つの引数の並びで表せない。代わりに `docs/api` から `ri` と irb に引数の名前を出す。
- `Mat` で渡された点の型は変換しない。大きいデータの複製を黙って作ることになり、型の間違いにも気付けなくなる。
- `VariationalRefinement#calc_uv` の `flow_u` と `flow_v` は省略できない。空だと OpenCV が失敗する。
- `FlannBasedMatcher` は、学習したデータごと複製できない。OpenCV に実装がなく、`dup` と `clone` は `RbCV::Error` になる。

確かめていないこと。

- `bm3d_denoising` の `dst_step1` を省いた呼び出し。特許のため、`OPENCV_ENABLE_NONFREE` が無効だと必ず失敗する。有効なときの C++ の実装が空の `Mat` を渡しているのは確かめた。

## 公開前の点検

見つけて直したもの。

- `Mat` と `Contour` を継承したクラスの `new` と `dup` が、元のクラスのオブジェクトを返していた。加工の結果（`blur` など）と `Mat.imread` などのクラスメソッドは、継承していても `Mat` を返す。
- OpenCV 5.0.0 では、ないヘッダーのためにコンパイルの途中で止まる。`extconf.rb` が 5.1 以降かを先に確かめる。
- `Reg::MapperPyramid` の `num_lev_` などから、C++ の変数名に由来する末尾の `_` を取った。

問題がなかったもの。

- 開発中の OpenCV（`5.x` ブランチ、2026-12-30 の 5.2.0-dev）のヘッダーで、追加モジュール以外の C++ がコンパイルできる。リンクと実行、追加モジュールは確かめていない。
- 例外になる呼び出しも含む 10 種類の呼び出しを 16 秒ずつ繰り返しても、メモリーは増え続けない。
- `GC.auto_compact` を有効にし、別のスレッドで GC を動かし続けても、テストが通る。

OpenCV が非推奨にしたもののうち、`transposeND`、`dnn::Layer::finalize`、`dnn::Layer::run` を使っている。OpenCV が消したらコンパイルできなくなるので、Homebrew の新しい版で気付けるよう、CI を週 1 回動かす。
