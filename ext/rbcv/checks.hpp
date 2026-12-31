// Rejects arguments that make OpenCV 5.1 crash or never finish instead of raising.
// All were found by test/fuzz.rb. bin/generate-bindings decides which function gets which check.
#pragma once
#include "rbcv.hpp"
#include <opencv2/core/utility.hpp>

namespace rbcv {

inline void require(bool ok, const char* message) {
  if (!ok) throw std::invalid_argument(message);
}

// Turns off Intel IPP in this thread. Its remap and warp functions read outside the image
// for huge or NaN coordinates, and sometimes never finish even with ordinary matrices.
struct WithoutIpp {
  bool before = cv::ipp::useIPP();
  WithoutIpp() { cv::ipp::setUseIPP(false); }
  ~WithoutIpp() { cv::ipp::setUseIPP(before); }
};

// A kernel size of 0 is computed from sigma. A huge or NaN sigma means a kernel that takes forever or all memory.
inline void check_auto_kernel(bool automatic, double sigma) {
  require(!automatic || sigma <= 10000, "sigma is too large; give the kernel size");
}

inline void check_border(int type) {
  type &= ~cv::BORDER_ISOLATED;
  require(type >= 0 && type <= cv::BORDER_TRANSPARENT, "invalid border type");
}

// The bilateral filter looks up a table by the difference of two pixels, which must be finite.
inline void check_finite_range(const cv::Mat& image) {
  require(image.depth() != CV_32F || cv::checkRange(image, true, nullptr, -5e37, 5e37),
          "the image has NaN, infinite or huge values");
}

// Filling visits every row between the points, also outside the image.
inline void check_coordinates(const cv::Mat& points, cv::Point offset = {}) {
  constexpr double limit = 1 << 24;
  double min = 0, max = 0;
  if (!points.empty()) cv::minMaxLoc(points.reshape(1), &min, &max);
  require(min >= -limit && max <= limit && std::abs(static_cast<double>(offset.x)) <= limit &&
              std::abs(static_cast<double>(offset.y)) <= limit,
          "the coordinates are too large");
}

// The fast path of the box filter reads outside the image.
inline void check_anchor(cv::Size ksize, cv::Point anchor) {
  require(anchor.x >= -1 && anchor.y >= -1 && anchor.x < ksize.width && anchor.y < ksize.height,
          "the anchor is outside the kernel");
}

// i -> next[i] -> next[next[i]] ... always ends with a negative number.
inline bool ends(const std::vector<int>& next) {
  std::vector<int> visited(next.size(), -1);
  for (int start = 0; start < static_cast<int>(next.size()); ++start) {
    int i = start;
    while (i >= 0 && visited[i] < 0) {
      visited[i] = start;
      i = next[i];
    }
    if (i >= 0 && visited[i] == start) return false;
  }
  return true;
}

// drawContours follows the indexes without looking at them. Each element: next, previous, first child, parent.
inline void check_hierarchy(const cv::Mat& hierarchy, size_t contours) {
  if (hierarchy.empty()) return;
  const char* message = "hierarchy must come from find_contours and match the contours";
  require(hierarchy.type() == CV_32SC4 && hierarchy.dims <= 2 && hierarchy.rows == 1 && hierarchy.total() == contours,
          message);
  const cv::Vec4i* h = hierarchy.ptr<cv::Vec4i>();
  int n = static_cast<int>(contours);
  std::vector<int> next(n), parent(n);
  for (int i = 0; i < n; ++i) {
    for (int k = 0; k < 4; ++k) require(h[i][k] >= -1 && h[i][k] < n, message);
    next[i] = h[i][0];
    parent[i] = h[i][3];
  }
  for (int i = 0; i < n; ++i) {
    require(next[i] < 0 || (h[next[i]][1] == i && parent[next[i]] == parent[i]), message);
    require(h[i][2] < 0 || parent[h[i][2]] == i, message);
  }
  require(ends(next) && ends(parent), message);
}

inline void check_images(const std::vector<cv::Mat>& images) {
  for (auto& image : images) require(!image.empty(), "an image is empty");
}

}  // namespace rbcv
