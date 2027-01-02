# セキュリティ

RbCV は受け取ったデータを C++ で書かれた OpenCV に渡します。OpenCV が異常終了すると分かっている引数やファイルは RbCV が拒否しますが、問題のあるデータをすべて見つけられるわけではありません。ほかの人から受け取ったデータを扱うときは、次の点に注意してください。

## モデルとインデックス

モデルやインデックスのファイルは信頼できる入手元のものだけを使ってください。ファイルに書かれた数値を、OpenCV がメモリー上の位置として使うことがあるためです。

| ファイルを使う機能 | RbCV による検査 |
|---|---|
| `ML`、`Face::FaceRecognizer`、`CascadeClassifier`、`FileStorage` の行列 | あり |
| `DNN`、`FLANN::Index#load`、`ANNIndex#load`、`Face::Facemark`、`XImgProc::StructuredEdgeDetection` | なし |

## 動画の入力元

利用者が入力した文字列を、そのまま `VideoCapture.new` や `VideoCapture.open` に渡さないでください。これらのメソッドはファイルのパス以外の文字列も受け付けます。FFmpeg は URL や再生リストも開き、GStreamer は文字列で指定されたパイプラインを実行します。文字列の代わりに `IO` を渡すか、渡す前にパスを確認してください。

動画ファイルの中で別のファイルが指定されていることもあります。手元のファイルだけを開けるようにするには、次の環境変数を設定します。

```sh
export OPENCV_FFMPEG_CAPTURE_OPTIONS="protocol_whitelist;file"
```

## 大きな画像

ファイルは小さくても、開くと非常に大きな画像になることがあります。OpenCV が開ける画像の上限は 2^30 画素で、大きさは 3 GB になります。この上限は環境変数 `OPENCV_IO_MAX_IMAGE_PIXELS` で下げられます。

## 更新と権限

OpenCV に加えて、libpng や FFmpeg など、画像や動画の読み込みに使うライブラリも更新してください。見知らぬ人から受け取ったファイルを処理する必要がある場合は、権限を制限したプロセスで処理してください。

## 脆弱性の報告

脆弱性を見つけたときは、公開の場に書かずに、[SECURITY.md](https://github.com/Doiyun/rbcv/blob/main/SECURITY.md) に書かれた方法で報告してください。
