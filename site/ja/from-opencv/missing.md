# 対応していない機能

次の機能は RbCV では使えません。

- C++ でしか意味のない機能: テンプレート、`Mat::ptr`、イテレーター、行列の式、アルゴリズムやレイヤーを自作するためのクラスなど。
- GPU を直接扱う機能: `UMat` や CUDA など。ただし、OpenCV が内部で OpenCL を使うことはあります（`RbCV::OCL` で確認できます）。
- C++ の型が違うだけのオーバーロードと、OpenCV 5.1 では必ずクラッシュする一部の関数。
- Tesseract による文字認識と、text モジュールの OCR デコーダー。ニューラルネットワークによる文字認識には `DNN::TextRecognitionModel` を使えます。

次の機能を使えるかどうかは、お使いの OpenCV によって変わります。

- opencv_contrib の追加モジュール: 使えるモジュールは `RbCV::CONTRIB_MODULES` で確認できます。
- ウィンドウ表示: GUI なしでビルドされた OpenCV で `imshow` などを呼び出すと、`RbCV::Error` が発生します。
