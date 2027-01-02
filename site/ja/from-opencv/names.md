# 名前の付け方

メソッド名はスネークケースです。OpenCV の関数は処理の対象になるオブジェクトのメソッドになっています。

## 関数

| 関数の種類 | OpenCV | RbCV |
|---|---|---|
| 最初の引数が画像や行列 | `cv::GaussianBlur(src, dst, ...)` | `Mat` のメソッド<br>`src.gaussian_blur(...)` |
| 最初の引数が輪郭 | `cv::arcLength(contour, true)` | `Contour` のメソッド<br>`contour.arc_length(true)` |
| `Mat` を作る | `cv::imread(path)` | `Mat` のクラスメソッド<br>`RbCV::Mat.imread(path)` |
| 複数の `Mat` を対等に扱う | `cv::merge(channels, dst)` | `Mat` のクラスメソッド<br>`RbCV::Mat.merge(channels)` |
| 対象を持たない | `cv::getTickCount()` | `RbCV` のモジュール関数<br>`RbCV.tick_count` |
| 名前空間の中で画像を処理する | `cv::ximgproc::thinning(src, dst)` | `Mat` のメソッド<br>`src.thinning` |
| `cv::fisheye` の中にある | `cv::fisheye::undistortImage(...)` | 名前空間の名前が先頭に付いたメソッド<br>`mat.fisheye_undistort_image(...)` |

輪郭のメソッドは `Mat` にもあります。座標が整数でない点は `Contour` ではなく `Mat` で表すためです。

## クラス

| 内容 | OpenCV | RbCV |
|---|---|---|
| 名前空間の中のクラス | `cv::dnn::Net`、`cv::ml::SVM` | `RbCV::DNN::Net`、`RbCV::ML::SVM` |
| オブジェクトを作る関数 | `cv::createCLAHE(2.0)`、`cv::ORB::create(1000)` | `RbCV::CLAHE.new(2.0)`、`RbCV::ORB.new(1000)` |
| 値の取得と設定 | `getClipLimit()`、`setClipLimit(3)` | `clip_limit`、`clip_limit = 3` |
| 引数が 2 つ以上の設定 | `setInput(blob, "x")` | `set_input(blob, "x")` |
| 真偽を返すもの | `isContourConvex(contour)`、`ocl::useOpenCL()` | `contour.convex?`、`RbCV::OCL.use_opencl?` |
| 開いているかどうかの確認と終了 | `isOpened()`、`release()` | `open?`、`close` |
| 呼び出しの演算子 | `operator()` | `apply` |

## get を残す 2 つのメソッド

メソッドの名前に `get` は付きません。例外は `get_affine_transform` と `get_perspective_transform` の 2 つです。どちらも `warp_affine` や `warp_perspective` に渡す行列を求めるメソッドで、`get` を外すと、点を変換する `perspective_transform` と区別できなくなるためです。

## 定数

定数の名前は OpenCV と同じです。ただし、`enum class` と `cv::TermCriteria` の値には、その名前が先頭に付きます。

| OpenCV | RbCV |
|---|---|
| `cv::COLOR_BGR2GRAY` | `RbCV::COLOR_BGR2GRAY` |
| `cv::dnn::DNN_BACKEND_OPENCV` | `RbCV::DNN::DNN_BACKEND_OPENCV` |
| `cv::OdometryType::DEPTH`（`enum class`） | `RbCV::ODOMETRY_TYPE_DEPTH` |
| `cv::TermCriteria::EPS` | `RbCV::TERM_CRITERIA_EPS` |

メソッドに渡すときは、定数の代わりに[シンボル](./arguments#定数の代わりのシンボル)も使えます。
