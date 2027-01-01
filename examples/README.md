# Examples

Each program does one thing, and runs on its own. Without arguments it shows its usage.

```sh
curl -O https://raw.githubusercontent.com/opencv/opencv/5.1.0/samples/data/pic1.png
ruby examples/contours.rb pic1.png out.png
```

The images are not part of RbCV. The links download those of OpenCV, and your own work too.
"Like" is the program in OpenCV's own samples that does something similar. The programs here are written for Ruby, not translated.

After `gem install rbcv`, `gem contents rbcv | grep examples/` shows where the programs are.

## Images

| Program | What it does | Images | Like |
|---|---|---|---|
| [contours.rb](contours.rb) | Outline and count dark shapes | [pic1.png](https://raw.githubusercontent.com/opencv/opencv/5.1.0/samples/data/pic1.png) | [findContours_demo.py](https://github.com/opencv/opencv/blob/5.1.0/samples/python/tutorial_code/ShapeDescriptors/find_contours/findContours_demo.py) |
| [edges.rb](edges.rb) | Find edges with Canny | [fruits.jpg](https://raw.githubusercontent.com/opencv/opencv/5.1.0/samples/data/fruits.jpg) | [CannyDetector_Demo.py](https://github.com/opencv/opencv/blob/5.1.0/samples/python/tutorial_code/ImgTrans/canny_detector/CannyDetector_Demo.py) |
| [find_color.rb](find_color.rb) | Find things by their color | [smarties.png](https://raw.githubusercontent.com/opencv/opencv/5.1.0/samples/data/smarties.png) | [threshold_inRange.py](https://github.com/opencv/opencv/blob/5.1.0/samples/python/tutorial_code/imgProc/threshold_inRange/threshold_inRange.py) |
| [histogram.rb](histogram.rb) | Draw the histogram of each channel | [fruits.jpg](https://raw.githubusercontent.com/opencv/opencv/5.1.0/samples/data/fruits.jpg) | [calcHist_Demo.py](https://github.com/opencv/opencv/blob/5.1.0/samples/python/tutorial_code/Histograms_Matching/histogram_calculation/calcHist_Demo.py) |
| [grabcut.rb](grabcut.rb) | Cut out what is in a rectangle | [messi5.jpg](https://raw.githubusercontent.com/opencv/opencv/5.1.0/samples/data/messi5.jpg) | [grabcut.py](https://github.com/opencv/opencv/blob/5.1.0/samples/python/grabcut.py) |
| [scan_document.rb](scan_document.rb) | Show a sheet of paper from straight above | [sudoku.png](https://raw.githubusercontent.com/opencv/opencv/5.1.0/samples/data/sudoku.png) | [perspective_correction.py](https://github.com/opencv/opencv/blob/5.1.0/samples/python/tutorial_code/features/Homography/perspective_correction.py) |
| [panorama.rb](panorama.rb) | Join photos into a panorama | [boat1.jpg](https://raw.githubusercontent.com/opencv/opencv_extra/5.x/testdata/stitching/boat1.jpg) to boat6.jpg | [stitching.py](https://github.com/opencv/opencv/blob/5.1.0/samples/python/snippets/stitching.py) |

## Finding things

| Program | What it does | Images | Like |
|---|---|---|---|
| [match_images.rb](match_images.rb) | Find an object in a photo with SIFT | [box.png](https://raw.githubusercontent.com/opencv/opencv/5.1.0/samples/data/box.png), [box_in_scene.png](https://raw.githubusercontent.com/opencv/opencv/5.1.0/samples/data/box_in_scene.png) | [SURF_FLANN_matching_homography_Demo.py](https://github.com/opencv/opencv/blob/5.1.0/samples/python/tutorial_code/features/feature_homography/SURF_FLANN_matching_homography_Demo.py) |
| [match_template.rb](match_template.rb) | Find the place of a small image in a large one | [pic1.png](https://raw.githubusercontent.com/opencv/opencv/5.1.0/samples/data/pic1.png), [templ.png](https://raw.githubusercontent.com/opencv/opencv/5.1.0/samples/data/templ.png) | [match_template.py](https://github.com/opencv/opencv/blob/5.1.0/samples/python/tutorial_code/imgProc/match_template/match_template.py) |
| [qrcode.rb](qrcode.rb) | Read and make QR codes | [link_ocv.jpg](https://raw.githubusercontent.com/opencv/opencv_extra/5.x/testdata/cv/qrcode/link_ocv.jpg) | [qrcode.py](https://github.com/opencv/opencv/blob/5.1.0/samples/python/qrcode.py) |
| [aruco.rb](aruco.rb) | Find and make ArUco markers | [singlemarkersoriginal.jpg](https://raw.githubusercontent.com/opencv/opencv_extra/5.x/testdata/cv/aruco/singlemarkersoriginal.jpg) | [aruco_detect_board_charuco.py](https://github.com/opencv/opencv/blob/5.1.0/samples/python/aruco_detect_board_charuco.py) |
| [faces.rb](faces.rb) | Find faces with a neural network | [messi5.jpg](https://raw.githubusercontent.com/opencv/opencv/5.1.0/samples/data/messi5.jpg), and the model [face_detection_yunet_2023mar.onnx](https://github.com/opencv/opencv_zoo/tree/main/models/face_detection_yunet) | [face_detect.py](https://github.com/opencv/opencv/blob/5.1.0/samples/dnn/face_detect.py) |
| [digits.rb](digits.rb) | Learn to read handwritten digits (needs the module ml of opencv_contrib) | [digits.png](https://raw.githubusercontent.com/opencv/opencv/5.1.0/samples/data/digits.png) | [digits.py](https://github.com/opencv/opencv_contrib/blob/5.1.0/modules/ml/samples/python/digits.py) |

## Videos

| Program | What it does | Images | Like |
|---|---|---|---|
| [video.rb](video.rb) | Change every frame of a video | [vtest.avi](https://raw.githubusercontent.com/opencv/opencv/5.1.0/samples/data/vtest.avi) | [video.py](https://github.com/opencv/opencv/blob/5.1.0/samples/python/video.py) |
| [motion.rb](motion.rb) | Mark what moves | [vtest.avi](https://raw.githubusercontent.com/opencv/opencv/5.1.0/samples/data/vtest.avi) | [bg_sub.py](https://github.com/opencv/opencv/blob/5.1.0/samples/python/tutorial_code/video/background_subtraction/bg_sub.py) |
| [optical_flow.rb](optical_flow.rb) | Follow points through a video | [vtest.avi](https://raw.githubusercontent.com/opencv/opencv/5.1.0/samples/data/vtest.avi) | [optical_flow.py](https://github.com/opencv/opencv/blob/5.1.0/samples/python/tutorial_code/video/optical_flow/optical_flow.py) |

## Cameras and windows

| Program | What it does | Images | Like |
|---|---|---|---|
| [calibrate.rb](calibrate.rb) | Calibrate a camera with photos of a chessboard | [left01.jpg](https://raw.githubusercontent.com/opencv/opencv/5.1.0/samples/data/left01.jpg) to left14.jpg (there is no left10.jpg) | [calibrate.py](https://github.com/opencv/opencv/blob/5.1.0/samples/python/calibrate.py) |
| [stereo_depth.rb](stereo_depth.rb) | Show how near things are, from two photos | [aloeL.jpg](https://raw.githubusercontent.com/opencv/opencv/5.1.0/samples/data/aloeL.jpg), [aloeR.jpg](https://raw.githubusercontent.com/opencv/opencv/5.1.0/samples/data/aloeR.jpg) | [stereo_match.py](https://github.com/opencv/opencv/blob/5.1.0/samples/python/stereo_match.py) |
| [window.rb](window.rb) | Show an image in a window with a trackbar and mouse clicks (needs a GUI in OpenCV) | [fruits.jpg](https://raw.githubusercontent.com/opencv/opencv/5.1.0/samples/data/fruits.jpg) | [AddingImagesTrackbar.py](https://github.com/opencv/opencv/blob/5.1.0/samples/python/tutorial_code/highgui/trackbar/AddingImagesTrackbar.py), [mouse_and_match.py](https://github.com/opencv/opencv/blob/5.1.0/samples/python/mouse_and_match.py) |
