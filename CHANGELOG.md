## [Unreleased]

- `RbCV::Mat` with the functions and constants of OpenCV's main modules, generated from its headers
- `Mat.from_array`, `Mat#to_a`, `Mat#shape`, crop and pixel access
- `RbCV::Contour`, `RbCV::RotatedRect`, `RbCV::KeyPoint` and `RbCV::DMatch`
- `RbCV::VideoCapture` for files, URLs and cameras, and `RbCV::VideoWriter`
- The other classes of these modules, such as `CLAHE`, `ORB`, `SIFT`, `BFMatcher`, `Subdiv2D` and `FileStorage`.
- Neural networks: `RbCV::DNN::Net`, `DNN::ClassificationModel`, `DNN::DetectionModel` and the others, and the feature detectors that use one (`ALIKED`, `DISK`, `XFeat`, `LightGlueMatcher`)
- Detection: `QRCodeDetector`, `QRCodeEncoder`, `Barcode::BarcodeDetector`, `Aruco`, `FaceDetectorYN` and `MCC`
- Video analysis: optical flow, `KalmanFilter`, trackers and background subtraction
- Calibration, stereo, photo (denoising, HDR, inpainting), point clouds, `Stitcher` and windows
- `Moments`, `UsacParams`, `FontFace`, `Animation` (animated GIF, PNG and WebP) and the other classes for the settings of single functions
- `RbCV::FLANN::Index`, with its settings as a Hash, also for `FlannBasedMatcher`
- `RbCV::Detail`: the parts of `Stitcher`, such as warpers, seam finders and blenders
- `RbCV.create_trackbar`, `RbCV.set_mouse_callback` and `RbCV.create_button` with blocks
- `VideoCapture` from an `IO`
- The modules of opencv_contrib that OpenCV was built with, such as `ML`, `Face`, `XImgProc`, `XFeatures2D`, `Optflow`, `Legacy` and `TrackerCSRT`; `RbCV::CONTRIB_MODULES` lists them
- What OpenCV keeps behind `OPENCV_ENABLE_NONFREE`, such as `XFeatures2D::SURF`. It raises `RbCV::Error` unless OpenCV was built with that option, and `RbCV::NONFREE` tells whether it was
