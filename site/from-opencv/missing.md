# What is missing

RbCV does not have:

- What only makes sense in C++: templates, `Mat::ptr`, iterators, matrix expressions, and the classes for writing algorithms or layers.
- `UMat`, CUDA and the other interfaces for GPUs. OpenCV may still use OpenCL by itself; see `RbCV::OCL`.
- Second overloads that differ only in C++ types, and a few functions that always crash in OpenCV 5.1.
- Text recognition with Tesseract and the OCR decoders of the module text. `DNN::TextRecognitionModel` recognizes text with a neural network.

These depend on your OpenCV:

- The modules of opencv_contrib. `RbCV::CONTRIB_MODULES` lists those that you have.
- Showing images in windows. If OpenCV was built without a GUI, `imshow` and the like raise `RbCV::Error`.
