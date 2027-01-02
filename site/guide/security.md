# Security

RbCV passes data to OpenCV, which is written in C++. It rejects arguments and files that are known to make OpenCV crash, but it cannot find everything. Watch out for the following when the data comes from someone else.

## Models and indexes

Load them only from sources you trust. Some files contain numbers that OpenCV uses as positions in memory.

| Files for | Checked by RbCV |
|---|---|
| `ML`, `Face::FaceRecognizer`, `CascadeClassifier`, and matrices in `FileStorage` | Yes |
| `DNN`, `FLANN::Index#load`, `ANNIndex#load`, `Face::Facemark`, `XImgProc::StructuredEdgeDetection` | No |

## Video sources

Do not pass strings from users to `VideoCapture.new` or `VideoCapture.open`. They take more than paths: FFmpeg also opens URLs and playlists, and GStreamer runs pipelines. Pass an `IO`, or check the path first.

A video can also name other files. To allow only local ones, set this environment variable:

```sh
export OPENCV_FFMPEG_CAPTURE_OPTIONS="protocol_whitelist;file"
```

## Large images

A small file can become a very large image. OpenCV stops at 2^30 pixels, which is 3 GB. Lower the limit with the environment variable `OPENCV_IO_MAX_IMAGE_PIXELS`.

## Updates and permissions

Update OpenCV and the libraries it reads images and videos with, such as libpng and FFmpeg. If you need to process files from strangers, do it in a process with few permissions.

## Report a vulnerability

Report it in private, as described in [SECURITY.md](https://github.com/Doiyun/rbcv/blob/main/SECURITY.md).
