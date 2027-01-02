# セキュリティ

RbCV は受け取ったデータを C++ で書かれた OpenCV に渡します。OpenCV が異常終了すると分かっている引数やファイルは拒否しますが、すべてを見つけられるわけではありません。ほかの人から受け取ったデータを扱うときは、次の点に気をつけてください。

## モデルとインデックス

信頼できる入手元のものだけを使ってください。ファイルの中の数値を、OpenCV がメモリー上の位置として使うことがあるためです。

| ファイルを使う機能 | RbCV による検査 |
|---|---|
| `ML`、`Face::FaceRecognizer`、`CascadeClassifier`、`FileStorage` の行列 | あり |
| `DNN`、`FLANN::Index#load`、`ANNIndex#load`、`Face::Facemark`、`XImgProc::StructuredEdgeDetection` | なし |

## 動画の指定

利用者が入力した文字列を、そのまま `VideoCapture.new` や `VideoCapture.open` に渡さないでください。ファイルのパス以外も受け付けるためです。FFmpeg は URL や再生リストも開き、GStreamer はパイプラインを実行します。`IO` を渡すか、先にパスを確かめてください。

動画ファイルの中で、ほかのファイルが指定されていることもあります。手元のファイルだけを許可するには、次の環境変数を設定します。

```sh
export OPENCV_FFMPEG_CAPTURE_OPTIONS="protocol_whitelist;file"
```

## 大きな画像

小さなファイルでも、開くと非常に大きな画像になることがあります。OpenCV の上限は 2^30 画素で、3 GB になります。環境変数 `OPENCV_IO_MAX_IMAGE_PIXELS` で上限を下げられます。

## 更新

OpenCV と、画像や動画の読み込みに使う libpng や FFmpeg などのライブラリを更新してください。見知らぬ人のファイルを処理する必要があるなら、権限を絞ったプロセスで処理してください。

## 脆弱性の報告

[SECURITY.md](https://github.com/Doiyun/rbcv/blob/main/SECURITY.md) の方法で、公開せずに報告してください。
