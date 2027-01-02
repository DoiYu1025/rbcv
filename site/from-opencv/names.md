# Names

Names are in snake_case, and a function is a method of the object that it works on.

## Functions

| Kind of function | OpenCV | RbCV |
|---|---|---|
| The first argument is an image or a matrix | `cv::GaussianBlur(src, dst, ...)` | A method of `Mat`<br>`src.gaussian_blur(...)` |
| The first argument is a contour | `cv::arcLength(contour, true)` | A method of `Contour`<br>`contour.arc_length(true)` |
| It makes a `Mat` | `cv::imread(path)` | A class method of `Mat`<br>`RbCV::Mat.imread(path)` |
| It takes several `Mat` objects of equal rank | `cv::merge(channels, dst)` | A class method of `Mat`<br>`RbCV::Mat.merge(channels)` |
| It has no object to work on | `cv::getTickCount()` | A module function of `RbCV`<br>`RbCV.tick_count` |
| It processes an image and is in a namespace | `cv::ximgproc::thinning(src, dst)` | A method of `Mat`<br>`src.thinning` |
| It is in `cv::fisheye` | `cv::fisheye::undistortImage(...)` | A method with the namespace in its name<br>`mat.fisheye_undistort_image(...)` |

`Mat` also has the methods for contours, because points that are not Integers are a `Mat` and not a `Contour`.

## Classes

| | OpenCV | RbCV |
|---|---|---|
| A class in a namespace | `cv::dnn::Net`, `cv::ml::SVM` | `RbCV::DNN::Net`, `RbCV::ML::SVM` |
| A function that makes an object | `cv::createCLAHE(2.0)`, `cv::ORB::create(1000)` | `RbCV::CLAHE.new(2.0)`, `RbCV::ORB.new(1000)` |
| Reading and setting a value | `getClipLimit()`, `setClipLimit(3)` | `clip_limit`, `clip_limit = 3` |
| Setting with several arguments | `setInput(blob, "x")` | `set_input(blob, "x")` |
| True or false | `isContourConvex(contour)`, `ocl::useOpenCL()` | `contour.convex?`, `RbCV::OCL.use_opencl?` |
| Checking whether it is open, and closing | `isOpened()`, `release()` | `open?`, `close` |
| The call operator | `operator()` | `apply` |

## Two methods keep get

Method names leave out `get`, except in `get_affine_transform` and `get_perspective_transform`. These two compute the matrix that `warp_affine` and `warp_perspective` need. Without `get`, the second one would have the name of `perspective_transform`, which transforms points.

## Constants

Constants keep their names. The values of an `enum class` and of `cv::TermCriteria` get that name as a prefix.

| OpenCV | RbCV |
|---|---|
| `cv::COLOR_BGR2GRAY` | `RbCV::COLOR_BGR2GRAY` |
| `cv::dnn::DNN_BACKEND_OPENCV` | `RbCV::DNN::DNN_BACKEND_OPENCV` |
| `cv::OdometryType::DEPTH`, an `enum class` | `RbCV::ODOMETRY_TYPE_DEPTH` |
| `cv::TermCriteria::EPS` | `RbCV::TERM_CRITERIA_EPS` |

Arguments also take a [symbol](./arguments#symbols-for-constants) instead of a constant.
