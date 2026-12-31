## [Unreleased]

- `RbCV::Mat` with the functions and constants of OpenCV's main modules, generated from its headers. Not yet: functions that use `Moments`, `UsacParams`, `Animation`, `FontFace` and a few other types
- `Mat.from_array`, `Mat#to_a`, `Mat#shape`, crop and pixel access
- `RbCV::Contour`, `RbCV::RotatedRect`, `RbCV::KeyPoint` and `RbCV::DMatch`
- `RbCV::VideoCapture` for files, URLs and cameras, and `RbCV::VideoWriter`
- The other classes of these modules, such as `CLAHE`, `ORB`, `SIFT`, `BFMatcher`, `Subdiv2D` and `FileStorage`.
- Neural networks: `RbCV::DNN::Net`, `DNN::ClassificationModel`, `DNN::DetectionModel` and the others, and the feature detectors that use one (`ALIKED`, `DISK`, `XFeat`, `LightGlueMatcher`)
- Detection: `QRCodeDetector`, `QRCodeEncoder`, `Barcode::BarcodeDetector`, `Aruco`, `FaceDetectorYN` and `MCC`
- Video analysis: optical flow, `KalmanFilter`, trackers and background subtraction
- Calibration, stereo, photo (denoising, HDR, inpainting), point clouds, `Stitcher` and windows
