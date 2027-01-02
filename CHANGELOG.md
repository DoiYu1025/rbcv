## [Unreleased]

- The documentation is a site now, in English and Japanese: https://doiyun.github.io/rbcv/. The guide for people who know OpenCV is part of it, and so is a search for methods and symbols

## [0.1.1] - 2027-01-01

- The author and the GitHub account are now named Doiyun, and the repository is at https://github.com/Doiyun/rbcv

## [0.1.0] - 2027-01-01

- `RbCV::Mat` with the functions and constants of OpenCV's main modules, generated from its headers
- `Mat.from_array`, `Mat#to_a`, `Mat#shape`, crop and pixel access
- `Mat.new` with a color, `Mat#fill`, `Mat#[]=`, `Mat#size`, `Mat#width` and `Mat#height`
- `Mat#convert_to` changes the type of the elements, as `convertTo` does in C++
- A guide to the differences from OpenCV, in English and Japanese, and tables of all names
- Programs for common tasks in `examples/`, such as calibration, panoramas and following motion
- `RbCV::Contour`, `RbCV::RotatedRect`, `RbCV::KeyPoint` and `RbCV::DMatch`
- Points, sizes, rectangles and termination criteria are `RbCV::Point`, `Point3`, `Size`, `Rect` and `TermCriteria`; arrays also work as arguments
- Methods with several results return an object with names, such as `Mat::MinMaxLocResult`, and detectors return one object for each thing that they find, such as `DetectedFace`, `LineSegment` or `Mat::Circle`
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
- `Mat#==` compares the content, and `Mat#inspect` shows the size and type
- `Mat#mean`, `Mat#sum` and `Mat#trace` return one number for each channel
- `FileNode#value`, `FileNode#children` and `FileNode#each` read lists and maps in a `FileStorage`
- Symbols for the constants of OpenCV: `image.cvt_color(:bgr2gray)`, `[:binary, :otsu]` for combined flags, and `params: { jpeg_quality: 90 }`. `docs/symbols.md` lists them
- Arrays of points and small matrices as arguments, also with Floats; `Mat.from_points` and `Mat#points`
- Arguments that a function reads and writes, such as the mask of `grab_cut`, can be left out with keywords
- The documentation for `ri` and irb has the names of all arguments
- Damaged models, cascades, point clouds and matrices in files raise `RbCV::Error` instead of crashing
- What OpenCV keeps behind `OPENCV_ENABLE_NONFREE`, such as `XFeatures2D::SURF`. It raises `RbCV::Error` unless OpenCV was built with that option, and `RbCV::NONFREE` tells whether it was
