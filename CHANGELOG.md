## [Unreleased]

- `RbCV::Mat` with the functions and constants of OpenCV's core, imgproc, geometry, features and imgcodecs modules, generated from its headers. Not yet: functions that use `Moments`, `UsacParams`, `Animation`, `FontFace` and a few other types
- `Mat.from_array`, `Mat#to_a`, `Mat#shape`, crop and pixel access
- `RbCV::Contour`, `RbCV::RotatedRect`, `RbCV::KeyPoint` and `RbCV::DMatch`
- `RbCV::VideoCapture` for files, URLs and cameras, and `RbCV::VideoWriter`
- The other classes of these modules, such as `CLAHE`, `ORB`, `SIFT`, `BFMatcher`, `Subdiv2D` and `FileStorage`. Not yet: `ALIKED`, `DISK`, `XFeat` and `LightGlueMatcher`, which need OpenCV's dnn module
