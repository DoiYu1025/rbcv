# 使用例

次の 3 つのページにはプログラムの全体と処理前後の画像を載せています。Python と C++ で書いた同じプログラムとも見比べられます。

<Cards :items="[
  { link: '/ja/examples/find-color', image: 'red-found.png', title: '赤いボールを見つける', text: '色で見分け、印を付けて位置を調べる' },
  { link: '/ja/examples/outlines', image: 'shapes-found.png', title: '図形の輪郭を描いて見分ける', text: '角の数で図形を見分ける' },
  { link: '/ja/examples/straighten-page', image: 'page-straight.png', title: '書類の写真をまっすぐにする', text: '紙を真上から見た形に直す' },
]" />

ほかの処理をするプログラムはリポジトリの[サンプルプログラム](https://github.com/Doiyun/rbcv/tree/main/examples)にあります。試すための画像の入手先も載せています。

## 短い例

以下の例の `image` はカラー画像、`gray` はグレースケール画像です。

### 円と直線を見つける

```ruby
gray.gaussian_blur([5, 5], 0).hough_circles(:gradient, 1, 20, param2: 30).each do |circle|
  image.circle(circle.center.round, circle.radius.round, [0, 255, 0], thickness: 2)
end
gray.canny(50, 150).hough_lines_p(1, Math::PI / 180, 50, min_line_length: 50).each do |line|
  image.line(line.pt1, line.pt2, [0, 0, 255], thickness: 2)
end
```

### 動画を書き出す

```ruby
codec = RbCV::VideoWriter.fourcc(*"mp4v".chars)
RbCV::VideoWriter.open("out.mp4", codec, 30, [640, 480]) do |video|
  60.times { |i| video << RbCV::Mat.new(480, 640, :cv_8uc3).circle([i * 10, 240], 20, [0, 0, 255], :filled) }
end
```

### 動画を読み込む

読み込む動画として、ファイル、URL、カメラの番号を指定できます。次の例では 30 フレームごとに 1 枚の画像を保存します。

```ruby
RbCV::VideoCapture.open("out.mp4") do |video|
  puts "#{video.width}x#{video.height}, #{video.fps} fps"
  video.each_with_index { |frame, i| frame.imwrite("frame_#{i}.png") if (i % 30).zero? }
end
```

### 2 枚の画像に共通する点を見つける

```ruby
orb = RbCV::ORB.new(nfeatures: 1000)
first = orb.detect_and_compute(image1, nil)
second = orb.detect_and_compute(image2, nil)
matches = RbCV::BFMatcher.new(:hamming, true).match(first.descriptors, second.descriptors).min_by(50, &:distance)

RbCV::Mat.draw_matches(image1, first.keypoints, image2, second.keypoints, matches).imwrite("matches.png")
```

### 写真をつなぎ合わせる

```ruby
panorama = RbCV::Stitcher.new.stitch([left, right])
```

### アニメーションを書き出す

```ruby
RbCV::Animation.new(frames: frames, durations: [100] * frames.size).imwrite("out.gif")
```

### QR コードを読み取る

```ruby
code = RbCV::QRCodeDetector.new.detect_and_decode(image)
puts code.text unless code.text.empty?
```

### ニューラルネットワークで画像を分類する

```ruby
model = RbCV::DNN::ClassificationModel.new("classifier.onnx")
model.set_input_params(1 / 255.0, [224, 224], [0, 0, 0], true)
best = model.classify(image)
puts "class #{best.class_id}: #{best.confidence}"
```

### 顔を見つける

OpenCV が公開しているモデル [YuNet](https://github.com/opencv/opencv_zoo/tree/main/models/face_detection_yunet) を使います。

```ruby
detector = RbCV::FaceDetectorYN.new("face_detection_yunet_2023mar.onnx", "", image.size)
detector.detect(image).each do |face|
  image.rectangle(face.rect, [0, 255, 0], 2)
  image.circle(face.nose.round, 3, [0, 0, 255])
end
```

### SVM を学習させて分類する

opencv_contrib の ml モジュールが必要です。

```ruby
samples = RbCV::Mat.from_array([[1, 1], [2, 1], [8, 9], [9, 8]], :cv_32fc1)
labels = RbCV::Mat.from_array([[0], [0], [1], [1]], :cv_32sc1)
svm = RbCV::ML::SVM.new
svm.train(samples, :row_sample, labels)
svm.predict(RbCV::Mat.from_array([[7, 7]], :cv_32fc1)).results.to_a # => [[1.0]]
```

### ウィンドウのトラックバーを使う

Homebrew の OpenCV など、GUI に対応した OpenCV が必要です。

```ruby
RbCV.named_window("edges")
RbCV.create_trackbar("threshold", "edges", 50, 255) { |value| gray.canny(value, value * 2).imshow("edges") }
RbCV.wait_key
```
