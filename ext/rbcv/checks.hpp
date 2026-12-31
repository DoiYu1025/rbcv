// Rejects arguments that make OpenCV 5.1 crash or never finish instead of raising.
// All were found by test/fuzz.rb. bin/generate-bindings decides which function gets which check.
#pragma once
#include "rbcv.hpp"
#include <opencv2/core/utility.hpp>
#include <opencv2/features.hpp>
#include <opencv2/geometry.hpp>
#include <opencv2/imgproc.hpp>
#include <opencv2/videoio.hpp>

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

// Filling visits every row between the points, also outside the image. Other functions overflow.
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

// drawMatches checks these itself, but not for the matches of knnMatch.
inline void check_matches(const std::vector<cv::DMatch>&, const std::vector<char>&, size_t, size_t) {}
inline void check_matches(const std::vector<std::vector<cv::DMatch>>& matches,
                          const std::vector<std::vector<char>>& mask, size_t queries, size_t trains) {
  require(mask.empty() || mask.size() == matches.size(), "matches_mask must have the shape of the matches");
  for (size_t i = 0; i < matches.size(); ++i) {
    require(mask.empty() || mask[i].size() == matches[i].size(), "matches_mask must have the shape of the matches");
    for (auto& match : matches[i])
      require(match.queryIdx >= 0 && static_cast<size_t>(match.queryIdx) < queries && match.trainIdx >= 0 &&
                  static_cast<size_t>(match.trainIdx) < trains,
              "there is no key point with the number of the match");
  }
}

// CLAHE divides by the number of tiles.
inline void check_tiles(cv::Size tiles) {
  require(tiles.width > 0 && tiles.height > 0 && tiles.width <= 1 << 12 && tiles.height <= 1 << 12,
          "the number of tiles is out of range");
}

// GeneralizedHough walks to these angles in steps of 360 degrees, and overflows with the others.
inline void check_hough(const cv::GeneralizedHough& hough) {
  require(hough.getMinDist() < 1 << 20, "min_dist is too large");
  auto guil = dynamic_cast<const cv::GeneralizedHoughGuil*>(&hough);
  if (!guil) return;
  require(std::abs(guil->getXi()) <= 360 && std::abs(guil->getAngleEpsilon()) <= 360, "the angle is out of range");
  require(!(guil->getAngleStep() < 1e-4), "angle_step is too small");
  require(!(guil->getMaxScale() / guil->getScaleStep() > 1e7), "scale_step is too small");
}

// Subdiv2D checks its edges and vertices only in debug builds.
struct SubdivSize : cv::Subdiv2D {
  static size_t edges(const cv::Subdiv2D& s) { return (s.*&SubdivSize::qedges).size(); }
  static size_t vertices(const cv::Subdiv2D& s) { return (s.*&SubdivSize::vtx).size(); }
};
inline void check_edge(const cv::Subdiv2D& s, int edge) {
  require(edge >= 0 && static_cast<size_t>(edge >> 2) < SubdivSize::edges(s), "there is no such edge");
}
inline void check_vertex(const cv::Subdiv2D& s, int vertex) {
  require(vertex >= 0 && static_cast<size_t>(vertex) < SubdivSize::vertices(s), "there is no such vertex");
}

// ANNIndex mixes up its memory and its files when it is not used in this order.
enum IndexState { INDEX_NEW, INDEX_ON_DISK, INDEX_FILLED, INDEX_FILLED_ON_DISK, INDEX_BUILT, INDEX_BROKEN };

inline void check_index(bool ok, int state, const char* message) {
  if (state == INDEX_BROKEN) message = "the index cannot be used after a failure";
  if (!ok || state == INDEX_BROKEN) throw Rice::Exception(rb_eError, "%s", message);
}

}  // namespace rbcv
