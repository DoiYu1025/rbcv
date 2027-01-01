// Rejects arguments that make OpenCV 5.1 crash or never finish instead of raising.
// All were found by test/fuzz.rb. bin/generate-bindings decides which function gets which check.
#pragma once
#include "rbcv.hpp"
#include <cstring>
#include <typeinfo>
#include <opencv2/core/utility.hpp>
#include <opencv2/features.hpp>
#include <opencv2/geometry.hpp>
#include <opencv2/imgcodecs.hpp>
#include <opencv2/imgproc.hpp>
#include <opencv2/objdetect.hpp>
#include <opencv2/video.hpp>
#include <opencv2/stitching.hpp>
#include <opencv2/stitching/detail/timelapsers.hpp>
#include <opencv2/videoio.hpp>
#include <fstream>
#include <sstream>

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
  require(!automatic || sigma <= 10000, "sigma is too large");
}

inline void check_border(int type) {
  type &= ~cv::BORDER_ISOLATED;
  require(type >= 0 && type <= cv::BORDER_TRANSPARENT, "invalid border type");
}

// With NaN or infinite distances, OpenCV looks for the farthest point forever.
inline void check_near(const cv::Mat& points) {
  require(points.depth() != CV_32F || cv::checkRange(points, true, nullptr, -1e15, 1e15), "the points must be finite and below 1e15");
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

// OpenCV walks around the hull of the points until their distance from an edge falls by more than 0.00001. When the hull is
// thinner than that for each corner, it never falls, and OpenCV never returns.
inline void check_width(const cv::Mat& points) {
  int count = points.checkVector(2);
  if (count <= 3 || (points.depth() != CV_32F && points.depth() != CV_32S)) return;
  std::vector<cv::Point2f> hull;
  cv::Mat list = points.isContinuous() ? points : points.clone();
  list.reshape(2, count).convertTo(list, CV_32F);
  cv::convexHull(list, hull, true);
  if (hull.size() <= 3) return;
  cv::Size2f size = cv::minAreaRect(hull).size;
  // Coordinates of the type float are not exact either.
  double thin = std::max(2e-5 * static_cast<double>(hull.size()), 1e-6 * cv::norm(points, cv::NORM_INF));
  require(std::min(size.width, size.height) > thin,
          "the points are too close to each other or to a line");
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

// OpenCV 5 takes the size of a matrix from a file as it is. A negative or a very large one makes it write outside the memory.
inline void check_matrix(const cv::FileNode& node) {
  if (!node.isMap() || !node["dt"].isString()) return;  // OpenCV raises
  double total = 1;
  auto multiply = [&](const cv::FileNode& size) {
    int64_t n = size.isInt() ? static_cast<int64_t>(size) : -1;
    check(n >= 0 && n <= INT_MAX, "the size of a matrix is damaged");
    total *= static_cast<double>(n);
  };
  if (!node["rows"].empty()) {
    multiply(node["rows"]);
    multiply(node["cols"]);
  } else {
    for (const auto& size : node["sizes"]) multiply(size);
  }
  check(total <= static_cast<double>(node["data"].size()), "the size of a matrix is damaged");
}

inline bool is_matrix(const cv::FileNode& node) {
  return node.isMap() && !node["dt"].empty() && (!node["rows"].empty() || !node["sizes"].empty());
}

// Checks all matrices in the node.
inline void check_matrices(const cv::FileNode& node, int depth = 0) {
  check(depth < 100, "the file is nested too deeply");
  if (!node.isMap() && !node.isSeq()) return;
  if (is_matrix(node)) return check_matrix(node);
  for (const auto& child : node) {
    if (node.isSeq() && !child.isMap() && !child.isSeq()) return;  // a list of numbers, which may be long
    check_matrices(child, depth + 1);
  }
}

// Calls the block with the file, unless OpenCV cannot read it and will raise.
template <typename Check>
void check_file(const std::string& path, Check check_storage) {
  cv::FileStorage file;
  try {
    if (!file.open(path, cv::FileStorage::READ)) return;
  } catch (const cv::Exception&) {
    return;
  }
  check_storage(file);
}

inline void check_matrix_file(const std::string& path) {
  check_file(path, [](const cv::FileStorage& file) { check_matrices(file.root()); });
}

// OpenCV makes room for as many points and faces as the header of a PLY file says.
inline void check_ply_header(const std::string& path) {
  if (path.size() < 4 || (path.compare(path.size() - 4, 4, ".ply") != 0 && path.compare(path.size() - 4, 4, ".PLY") != 0)) return;
  std::ifstream file(path, std::ios::binary);
  if (!file || !file.seekg(0, std::ios::end)) return;
  auto size = static_cast<unsigned long long>(file.tellg());
  file.seekg(0);
  std::string line;
  while (std::getline(file, line) && line.compare(0, 10, "end_header") != 0) {
    std::istringstream words(line);
    std::string element, name;
    unsigned long long count = 0;
    if (line.compare(0, 7, "element") != 0 || !(words >> element >> name)) continue;
    check((words >> count) && count <= size, "the file has fewer elements than its header says", path);
  }
}

// initialize_copy, for dup and clone of a DescriptorMatcher.
template <typename T>
VALUE copy_matcher(VALUE self, VALUE other) {
  return Rice::detail::cpp_protect([&]() -> VALUE {
    Ref<T> source;
    source.lock(other);
    return initialize<T>(self, std::dynamic_pointer_cast<T>(source->clone()));
  });
}

// An image for the sums of accumulate.
inline void prepare_sum(cv::Mat& sum, const cv::Mat& src) {
  if (sum.empty()) sum = cv::Mat::zeros(src.size(), CV_MAKETYPE(src.depth() == CV_64F ? CV_64F : CV_32F, src.channels()));
}

// ANNIndex mixes up its memory and its files when it is not used in this order.
enum IndexState { INDEX_NEW, INDEX_ON_DISK, INDEX_FILLED, INDEX_FILLED_ON_DISK, INDEX_BUILT, INDEX_BROKEN };

inline void check_index(bool ok, int state, const char* message) {
  if (state == INDEX_BROKEN) message = "the index cannot be used after a failure";
  if (!ok || state == INDEX_BROKEN) throw Rice::Exception(rb_eError, "%s", message);
}

// These classes use the settings of new and of the setters to look into buffers that apply or calc has made.
enum ModelState { MODEL_NEW, MODEL_READY, MODEL_CHANGED };

inline int size_state(const cv::Mat& image) { return (image.rows << 15 | image.cols) + 1; }
inline cv::Size state_size(int state) { return {(state - 1) & 32767, (state - 1) >> 15}; }

// TrackerMIL takes random boxes of 9 pixels or more out of the object, made of two halves, until they fit.
inline void check_box(const cv::Mat& image, const cv::Rect& box) {
  require(image.rows < 1 << 15 && image.cols < 1 << 15, "the image is too large");
  require(box.x >= 0 && box.y >= 0 && box.width > 0 && box.height > 0 && box.width < image.cols - 1 - box.x &&
              box.height < image.rows - 1 - box.y,
          "the box must be inside the image");
  int w = box.width - 1, h = box.height - 1;
  require(std::max(w * (h / 2), w / 2 * h) * 2 >= 9, "the box is too small");
}

// These cut out up to four times the box, and add what is outside the image. So a wrong box takes all the memory, or
// overflows and is copied from outside the image.
inline void check_dnn_tracker(cv::Tracker& tracker, const cv::Mat& image, const cv::Rect& box) {
  if (!dynamic_cast<cv::TrackerVit*>(&tracker) && !dynamic_cast<cv::TrackerNano*>(&tracker) &&
      !dynamic_cast<cv::TrackerDaSiamRPN*>(&tracker))
    return;
  require(image.rows < 1 << 15 && image.cols < 1 << 15, "the image is too large");
  require(box.width > 0 && box.height > 0 && box.width <= 2 * image.cols && box.height <= 2 * image.rows,
          "the box must not be empty, and at most twice as large as the image");
  require(box.x < image.cols && box.y < image.rows && box.x > -box.width && box.y > -box.height,
          "the box must reach into the image");
}

inline void check_photo(const cv::Mat& image, float sigma_s, float sigma_r) {
  require(image.type() == CV_8UC3, "the image must have the type CV_8UC3");
  require(image.rows > 1 && image.cols > 1, "the image is too small");
  require(sigma_s > 0 && sigma_s < 1e6 && sigma_r > 0 && sigma_r < 1e6, "sigma is out of range");
}

// In checks_contrib.hpp and checks_models.hpp.
void check_contrib_model(const cv::Algorithm& object, const cv::FileNode& model);
void check_contrib_flow(cv::DenseOpticalFlow& flow, const cv::Mat& a, const cv::Mat& b);
int check_contrib_flow(cv::SparseOpticalFlow& flow, const cv::Mat& a, const cv::Mat& b, cv::Mat& points, cv::Mat& next);
void check_features(cv::Feature2D& detector, const std::vector<cv::Mat>& images, const std::vector<cv::Mat>& masks,
                    const std::vector<std::vector<cv::KeyPoint>>& points = {}, bool tilted = false);
void check_affine_backend(cv::Feature2D& backend);
// DAISY keeps the radii of the first image, even if q_radius changes. So every call uses a new one.
void renew_daisy(Ref<cv::Feature2D>& detector);
// Whether Legacy.upgrade_tracking_api made the tracker.
bool is_upgraded(cv::Tracker& tracker);
void check_contrib_tracker(cv::Tracker& tracker, const cv::Mat& image, const cv::Rect& box);
inline bool is_contrib(const cv::Feature2D& detector) { return std::strstr(typeid(detector).name(), "xfeatures2d"); }

// For small images, OpenCV chooses the scales from the width alone. The patches then reach out of flat images.
inline void check_dis(cv::DenseOpticalFlow& flow, const cv::Mat& image) {
  auto* dis = dynamic_cast<cv::DISOpticalFlow*>(&flow);
  if (!dis || image.empty() || image.dims != 2) return;
  int patch = dis->getPatchSize(), finest = dis->getFinestScale();
  int stride = dis->getPatchStride();
  require(patch > 0 && stride > 0 && finest >= 0, "the patch size and the scales must be positive");
  // OpenCV reserves width / stride patches, but uses 1 + (width - patch) / stride.
  require(stride <= patch, "the patch stride must not be larger than the patch size");
  int shorter = std::min(image.cols, image.rows), longer = std::max(image.cols, image.rows);
  double possible = std::min(std::log2(longer / (4.0 * patch)) + 0.5, std::log2(std::max(shorter / patch, 1)));
  int coarsest_wanted = dis->getCoarsestScale();  // -1 is automatic
  if (possible >= finest && (coarsest_wanted == -1 || coarsest_wanted >= finest)) return;
  int chosen = finest == 3 || finest == 4 ? 12 : 8;
  int coarsest = std::max(0, static_cast<int>(std::floor(std::log2(2.0 * image.cols / (5 * chosen)))));
  require(shorter >> coarsest >= chosen, "the image is too small");
  require(stride <= chosen, "the patch stride is too large for this image");
}
// DISOpticalFlow::collectGarbage also removes objects that calc needs, so use a new one with the same settings.
inline bool renew_dis(const Ref<cv::DenseOpticalFlow>& flow) {
  auto* dis = dynamic_cast<cv::DISOpticalFlow*>(&*flow);
  if (!dis) return false;
  auto fresh = cv::DISOpticalFlow::create();
  fresh->setFinestScale(dis->getFinestScale());
  fresh->setCoarsestScale(dis->getCoarsestScale());
  fresh->setPatchSize(dis->getPatchSize());
  fresh->setPatchStride(dis->getPatchStride());
  fresh->setGradientDescentIterations(dis->getGradientDescentIterations());
  fresh->setVariationalRefinementIterations(dis->getVariationalRefinementIterations());
  fresh->setVariationalRefinementAlpha(dis->getVariationalRefinementAlpha());
  fresh->setVariationalRefinementDelta(dis->getVariationalRefinementDelta());
  fresh->setVariationalRefinementGamma(dis->getVariationalRefinementGamma());
  fresh->setVariationalRefinementEpsilon(dis->getVariationalRefinementEpsilon());
  fresh->setUseMeanNormalization(dis->getUseMeanNormalization());
  fresh->setUseSpatialPropagation(dis->getUseSpatialPropagation());
  flow.holder()->object = fresh;
  flow.state() = MODEL_NEW;
  return true;
}

inline void check_farneback(int poly_n, int window) {
  require(poly_n > 0 && poly_n < 100, "poly_n is out of range");
  require(window > 0 && window < 10000, "the window size is out of range");
}

inline void check_align(const cv::Mat& image, int max_bits, int type) {
  require(max_bits > 0, "max_bits must be positive");
  require(image.type() == type, type == CV_8UC1 ? "the image must have the type CV_8UC1" : "the image must have the type CV_8UC3");
  require(image.dims == 2 && image.rows > 1 && image.cols > 1, "the image is too small");
}

// OpenCV reads any image as CV_8UC3, and any mask with the size of the image.
inline void check_cloning(const cv::Mat& image, const cv::Mat& mask = cv::Mat()) {
  require(image.type() == CV_8UC3 && image.dims == 2, "the image must have the type CV_8UC3");
  require(image.rows > 2 && image.cols > 2, "the image is too small");
  require(mask.empty() || (mask.depth() == CV_8U && mask.channels() != 2 && mask.channels() <= 4 &&
                           mask.size() == image.size()),
          "the mask must have the type CV_8UC1 and the size of the image");
}

inline void check_windows(int part, int search) {
  require(part > 0 && search > 0, "the window sizes must be positive");
}

inline void check_camera(const cv::Mat& k) {
  require(k.dims == 2 && k.rows == 3 && k.cols == 3 && k.channels() == 1, "the camera matrix must be 3x3");
}

// Without a limit, some functions run until the result no longer changes, which may never happen.
inline void check_criteria(cv::TermCriteria& criteria) {
  criteria.type &= cv::TermCriteria::COUNT | cv::TermCriteria::EPS;
  if (criteria.type & cv::TermCriteria::COUNT) return;
  criteria.type |= cv::TermCriteria::COUNT;
  criteria.maxCount = 1000;
}

inline void check_finite(const cv::Point3f& p) {
  require(std::isfinite(p.x) && std::isfinite(p.y) && std::isfinite(p.z), "the point must be finite");
}

// OpenCV turns positions into indexes of voxels. It skips points with NaN, but infinity only becomes NaN afterwards.
inline void check_not_huge(const cv::Mat& points) {
  if (points.empty()) return;
  cv::Mat huge = cv::abs(points.reshape(1)) > 1e15;
  require(cv::countNonZero(huge) == 0, "the points must be below 1e15");
}
inline void check_pose(const cv::Mat& pose) {
  require(cv::checkRange(pose, true, nullptr, -1e15, 1e15), "the pose must have finite numbers below 1e15");
}

// The length of the longest side of the box around the points.
inline double cloud_span(const cv::Mat& points) {
  cv::Mat list = points.channels() == 1 && points.rows == 3 && points.cols != 3 ? cv::Mat(points.t()) : points.clone();
  list = list.reshape(1, static_cast<int>(list.total() * list.channels() / 3));
  double span = 0;
  for (int axis = 0; axis < 3; ++axis) {
    double min, max;
    cv::minMaxLoc(list.col(axis), &min, &max);
    span = std::max(span, max - min);
  }
  return span;
}

// ptcloud turns a list of points into one column with points = points.reshape(3, 1).t(). If it is one already, that reads
// and writes the same memory, and fails unless OpenCV has IPP, which it has not on ARM. So this gives it one row.
inline void lay_points(cv::Mat& points) {
  if (points.channels() != 3 || points.empty()) return;
  points = (points.isContinuous() ? points : points.clone()).reshape(3, 1);
}

// OpenCV computes the size of the cube and the number of levels with shifts of an int.
inline void check_octree(double resolution, cv::Mat& points, cv::Mat& colors) {
  require(points.depth() == CV_32F && points.total() * points.channels() % 3 == 0 && !points.empty() &&
              cv::checkRange(points),
          "the points must be finite numbers of the type CV_32FC3");
  double span = cloud_span(points);
  require(span > 0.5 && span < 1 << 30, "the points must span more than 0.5; multiply them");
  double levels = std::ceil(std::log2(std::exp2(std::ceil(std::log2(span))) / resolution));
  require(levels >= 1 && levels <= 30, "the resolution must be smaller than the points span, but not much smaller");
  lay_points(points);
  lay_points(colors);
}

inline void check_depth_points(const cv::Mat& depth, const cv::Mat& k, const cv::Mat& points) {
  check_camera(k);
  require(depth.dims == 2 && depth.channels() == 1 && points.dims == 2 && points.channels() == 2,
          "depth must have one channel and the points two");
  cv::Mat list;
  points.convertTo(list, CV_64F);
  for (auto i = list.begin<cv::Vec2d>(); i != list.end<cv::Vec2d>(); ++i)
    require((*i)[0] >= 0 && (*i)[0] < depth.cols && (*i)[1] >= 0 && (*i)[1] < depth.rows, "a point is outside the image");
}

// OpenCV reads the number of a level from the start of a row, as many rows as there are columns.
inline cv::Mat one_per_level(const cv::Mat& values, int type) {
  if (values.empty()) return values;
  require(values.dims <= 2 && values.channels() == 1 && values.total() <= 32, "give one number for each level");
  cv::Mat column, square;
  values.clone().reshape(1, static_cast<int>(values.total())).convertTo(column, type);
  cv::repeat(column, 1, column.rows, square);
  return square;
}

inline void check_triangles(cv::Mat& indices, cv::Mat& vertices) {
  lay_points(indices);
  lay_points(vertices);
  if (indices.empty()) return;
  double min, max;
  cv::minMaxLoc(indices.reshape(1), &min, &max);
  require(min >= 0 && max < static_cast<double>(vertices.total() * vertices.channels() / 3),
          "there is no vertex with the number of the triangle");
}

inline void check_ids(const cv::Mat& ids, size_t count, int type = CV_32S) {
  require(ids.empty() || (ids.type() == type || ids.type() == CV_32S && ids.total() == count * CV_MAT_CN(type)) &&
                             ids.isContinuous(),
          "ids must have the type CV_32S");
  require(ids.empty() || ids.total() * ids.channels() == count * CV_MAT_CN(type), "there must be one id for each marker");
}

inline void check_markers(const std::vector<cv::Mat>& corners) {
  for (auto& marker : corners)
    require(marker.type() == CV_32FC2 && marker.total() == 4 && marker.isContinuous(),
            "a marker must be four points of the type CV_32FC2");
}

// The search tree of OpenCV splits the points at their average, and never ends when that is not a number.
inline void check_cloud(const cv::Mat& points) {
  require(points.depth() <= CV_64F && cv::checkRange(points, true, nullptr, -1e15, 1e15), "the points must be finite numbers");
}

inline double scale_cloud(cv::Mat& points) {
  if (points.empty() || points.total() * points.channels() % 3 != 0) return 1;
  double span = cloud_span(points);
  if (span == 0 || (span > 0.5 && span < 1 << 29)) return 1;
  double scale = std::exp2(-std::floor(std::log2(span)));
  cv::Mat scaled;  // convertTo writes into the memory of a Mat that has the right type already
  points.convertTo(scaled, CV_32F, scale);
  points = scaled;
  return scale;
}

inline void check_views(const std::vector<cv::Mat>& objects, const std::vector<std::vector<cv::Mat>>& images,
                        const std::vector<cv::Size>& sizes, const cv::Mat& mask, const cv::Mat& models, const cv::Mat& flags) {
  require(!objects.empty() && !images.empty() && images.size() == sizes.size(), "there must be one image size for each camera");
  require(mask.type() == CV_8UC1 || mask.type() == CV_BoolC1, "the detection mask must have the type CV_8UC1");
  require(mask.isContinuous() && mask.rows == static_cast<int>(images.size()) && mask.cols == static_cast<int>(objects.size()),
          "the detection mask must have a row for each camera and a column for each frame");
  require(models.type() == CV_8UC1 && models.total() == images.size(), "there must be one model of the type CV_8UC1 for each camera");
  require(flags.empty() || (flags.type() == CV_32SC1 && flags.total() == images.size()),
          "there must be one flag of the type CV_32SC1 for each camera");
  size_t count = objects[0].total() * objects[0].channels() / 3;
  for (auto& object : objects)
    require(object.type() == objects[0].type() && object.size() == objects[0].size() && object.isContinuous(),
            "all frames must have the same number of object points");
  for (size_t camera = 0; camera < images.size(); ++camera) {
    require(images[camera].size() == objects.size(), "there must be image points for each frame");
    for (size_t frame = 0; frame < objects.size(); ++frame) {
      if (!mask.at<uchar>(static_cast<int>(camera), static_cast<int>(frame))) continue;
      const cv::Mat& points = images[camera][frame];
      require(points.depth() == CV_32F && points.isContinuous() && points.total() * points.channels() == 2 * count,
              "the image points must have the type CV_32FC2 and the number of the object points");
    }
  }
}

// Its three members can be set to anything.
inline void check_dictionary(const cv::aruco::Dictionary& d) {
  int size = d.markerSize;
  require(size > 0 && size < 100 && d.bytesList.type() == CV_8UC4 && d.bytesList.rows > 0 &&
              d.bytesList.cols == (size * size + 7) / 8,
          "the dictionary is not valid");
}

// OpenCV computes the size of its model as an int, from numbers that can be set to anything.
inline void check_background_model(cv::BackgroundSubtractor& b, const cv::Mat& image) {
  double values = 1;
  if (auto* knn = dynamic_cast<cv::BackgroundSubtractorKNN*>(&b)) {
    require(knn->getNSamples() > 0, "n_samples must be positive");
    values = 3.0 * knn->getNSamples() * (image.channels() + 1);
  } else if (auto* mog2 = dynamic_cast<cv::BackgroundSubtractorMOG2*>(&b)) {
    require(mog2->getNMixtures() > 0, "n_mixtures must be positive");
    values = 1.0 * mog2->getNMixtures() * (image.channels() + 2);
  }
  require(values * image.total() < INT_MAX, "the image is too large for so many samples");
}

inline void check_shapes(const std::vector<cv::MatShape>& shapes, const std::vector<int>& types) {
  require(!shapes.empty() && shapes.size() == types.size(), "give the shape and the type of each input");
}

// OpenCV only logs a failure to write points.
inline void check_writable(const std::string& path, const cv::Mat& vertices) {
  require(!vertices.empty(), "there are no points");
  std::string extension = path.substr(path.rfind('.') + 1);
  require(extension == "ply" || extension == "PLY" || extension == "obj" || extension == "OBJ",
          "the file name must end with .ply or .obj");
  check(std::ofstream(path).good(), "cannot write the file", path);
}

enum StitcherState { STITCHER_NEW, STITCHER_ESTIMATED, STITCHER_COMPOSED };

inline void check_masks(const std::vector<cv::Mat>& images, const std::vector<cv::Mat>& masks) {
  require(masks.empty() || masks.size() == images.size(), "there must be one mask for each image");
  for (size_t i = 0; i < masks.size(); ++i)
    require(masks[i].type() == CV_8UC1 && masks[i].size() == images[i].size(),
            "a mask must have the type CV_8UC1 and the size of its image");
}

inline void check_status(cv::Stitcher::Status status) {
  const char* message = status == cv::Stitcher::ERR_NEED_MORE_IMGS ? "the images do not overlap enough"
                        : status == cv::Stitcher::ERR_HOMOGRAPHY_EST_FAIL ? "cannot find how the images fit together"
                                                                          : "cannot adjust the cameras";
  check(status == cv::Stitcher::OK, message);
}

// OpenCV uses an index that has not been built without a check. The member is protected.
struct FlannIndex : cv::flann::Index {
  using cv::flann::Index::index;
};
inline void check_flann(const cv::flann::Index& index) {
  check(static_cast<const FlannIndex&>(index).index, "the index has not been built");
}
// LSH reads 8 bytes at once, also behind the end of shorter rows, and takes up to 30 different bits of a row.
// The trees of clusters split points forever when the distances are NaN or infinite.
inline void check_flann_columns(const cv::Mat& features) {
  require(features.empty() || features.depth() != CV_8U || features.cols >= 8, "FLANN needs at least 8 columns of CV_8UC1");
  require(cv::checkRange(features), "the features must be finite");
}
inline void check_flann_columns(const cv::DescriptorMatcher& matcher, const cv::Mat& descriptors) {
  if (dynamic_cast<const cv::FlannBasedMatcher*>(&matcher)) check_flann_columns(descriptors);
}
inline void check_flann_data(cv::Mat& features) {
  require(!features.empty() && features.dims == 2, "there are no features");
  check_flann_columns(features);
  if (!features.isContinuous()) features = features.clone();
}

inline void check_animation(const cv::Animation& animation) {
  auto& frames = animation.frames;
  require(!frames.empty() && frames.size() == animation.durations.size(), "every frame needs a duration");
  for (auto& frame : frames)
    require(!frame.empty() && frame.size() == frames[0].size() && frame.type() == frames[0].type(),
            "the frames must have the same size and type");
}

// OpenCV adds the sizes to the corners as int. ARM rounds a corner far away to INT_MAX, and then the sum is negative.
inline void check_corner_regions(const cv::Mat& image, const cv::Mat& corners, cv::Size region) {
  require(region.width >= 0 && region.height >= 0 && region.width <= image.cols && region.height <= image.rows,
          "the region must fit into the image");
  for (int i = 0, n = corners.checkVector(2, CV_32F); i < n; ++i) {
    cv::Point2f p = corners.at<cv::Point2f>(i);
    require(p.x >= 0 && p.y >= 0 && p.x <= image.cols && p.y <= image.rows, "the corners must be in the image");
  }
}

// ---- Stitching ----

// Images on a canvas. Their sizes and positions are added as int.
inline void check_placed(const std::vector<cv::Point>& corners, const std::vector<cv::Size>& sizes) {
  require(!corners.empty() && corners.size() == sizes.size(), "every image needs one corner");
  constexpr int limit = 1 << 24;
  for (size_t i = 0; i < corners.size(); ++i) {
    require(std::abs(static_cast<double>(corners[i].x)) <= limit && std::abs(static_cast<double>(corners[i].y)) <= limit,
            "the corners are too far away");
    require(!sizes[i].empty() && sizes[i].width <= limit && sizes[i].height <= limit, "invalid size of an image");
  }
}
inline std::vector<cv::Size> sizes_of(const std::vector<cv::UMat>& images) {
  std::vector<cv::Size> sizes;
  for (auto& image : images) sizes.push_back(image.size());
  return sizes;
}
inline void check_placed(const std::vector<cv::Point>& corners, const std::vector<cv::UMat>& images,
                         const std::vector<cv::UMat>& masks) {
  check_placed(corners, sizes_of(images));
  require(images.size() == masks.size(), "every image needs a mask");
  for (size_t i = 0; i < images.size(); ++i)
    require(masks[i].type() == CV_8UC1 && masks[i].size() == images[i].size(),
            "a mask must be CV_8UC1 and as large as its image");
}

inline void check_features(const cv::detail::ImageFeatures& features) {
  cv::Mat descriptors;
  features.descriptors.copyTo(descriptors);
  require(descriptors.rows == static_cast<int>(features.keypoints.size()), "every keypoint needs one row of descriptors");
  check_flann_columns(descriptors);
}

// The match of every image with every image, in rows.
inline void check_pairs(size_t images, const std::vector<cv::detail::MatchesInfo>& matches) {
  require(images > 0 && matches.size() == images * images, "every pair of images needs one MatchesInfo");
}
inline void check_estimator(cv::detail::Estimator& estimator, const std::vector<cv::detail::ImageFeatures>& features,
                            const std::vector<cv::detail::MatchesInfo>& matches,
                            const std::vector<cv::detail::CameraParams>& cameras) {
  check_pairs(features.size(), matches);
  for (auto& m : matches)
    require(m.H.empty() || (m.H.rows == 3 && m.H.cols == 3 && m.H.type() == CV_64FC1), "h must be a 3x3 CV_64FC1 matrix");
  require(cameras.empty() || cameras.size() == features.size(), "every image needs one camera");
  require(features.size() > 1 || !dynamic_cast<cv::detail::HomographyBasedEstimator*>(&estimator),
          "at least two images are necessary");
  auto* adjuster = dynamic_cast<cv::detail::BundleAdjusterBase*>(&estimator);
  if (!adjuster || dynamic_cast<cv::detail::NoBundleAdjuster*>(adjuster)) return;
  require(!cameras.empty(), "every image needs one camera");
  for (auto& camera : cameras)
    require(camera.R.rows == 3 && camera.R.cols == 3 && camera.R.type() == CV_32FC1, "r must be a 3x3 CV_32FC1 matrix");
  int used = 0;
  for (size_t i = 0; i < features.size(); ++i)
    for (size_t j = i + 1; j < features.size(); ++j) {
      auto& m = matches[i * features.size() + j];
      if (!(m.confidence > adjuster->confThresh())) continue;
      require(m.inliers_mask.size() == m.matches.size() &&
                  m.num_inliers == static_cast<int>(m.matches.size() - std::count(m.inliers_mask.begin(),
                                                                                  m.inliers_mask.end(), 0)),
              "inliers_mask and num_inliers must fit the matches");
      for (auto& match : m.matches)
        require(match.queryIdx >= 0 && match.trainIdx >= 0 && match.queryIdx < static_cast<int>(features[i].keypoints.size()) &&
                    match.trainIdx < static_cast<int>(features[j].keypoints.size()),
                "a match has the index of no keypoint");
      used += m.num_inliers;
    }
  check(used > 0, "no matches are reliable enough");
}

inline void check_exposures(cv::detail::ExposureCompensator& compensator, const std::vector<cv::Point>& corners,
                            const std::vector<cv::UMat>& images, const std::vector<cv::UMat>& masks) {
  check_placed(corners, images, masks);
  bool grey = dynamic_cast<cv::detail::GainCompensator*>(&compensator) ||
              dynamic_cast<cv::detail::NoExposureCompensator*>(&compensator);
  for (auto& image : images)
    require(image.type() == CV_8UC3 || (grey && image.type() == CV_8UC1), "invalid type of an image");
}
inline void check_gain(cv::detail::ExposureCompensator& compensator, int index) {
  if (dynamic_cast<cv::detail::NoExposureCompensator*>(&compensator)) return;
  std::vector<cv::Mat> gains;
  compensator.getMatGains(gains);
  require(index >= 0 && index < static_cast<int>(gains.size()), "there is no gain for this image");
}

// The members are protected.
struct BlenderCanvas : cv::detail::Blender {
  using cv::detail::Blender::dst_;
  using cv::detail::Blender::dst_roi_;
};
struct TimelapserCanvas : cv::detail::Timelapser {
  using cv::detail::Timelapser::dst_;
  using cv::detail::Timelapser::dst_roi_;
};
inline void check_blender(const cv::detail::Blender& blender, const cv::Mat* image = nullptr,
                          const cv::Mat* mask = nullptr, cv::Point corner = {}) {
  auto& canvas = static_cast<const BlenderCanvas&>(blender);
  check(!canvas.dst_.empty() && canvas.dst_.size() == canvas.dst_roi_.size(), "call prepare first");
  if (!image) return;
  require(!image->empty() && mask->type() == CV_8UC1 && mask->size() == image->size(),
          "the mask must be CV_8UC1 and as large as the image");
  check_placed({corner}, {image->size()});
  cv::Rect place(corner, image->size());
  require((canvas.dst_roi_ & place) == place, "the image is outside the area given to prepare");
}
inline void check_timelapser(const cv::detail::Timelapser& timelapser) {
  auto& canvas = static_cast<const TimelapserCanvas&>(timelapser);
  check(!canvas.dst_.empty() && canvas.dst_.size() == canvas.dst_roi_.size(), "call prepare first");
}

inline void check_seams(cv::detail::SeamFinder& finder, const std::vector<cv::UMat>& images,
                        const std::vector<cv::Point>& corners, const std::vector<cv::UMat>& masks) {
  if (images.empty() && corners.empty() && masks.empty()) return;
  check_placed(corners, images, masks);
  bool floats = dynamic_cast<cv::detail::GraphCutSeamFinder*>(&finder);
  if (!floats && !dynamic_cast<cv::detail::DpSeamFinder*>(&finder)) return;
  for (auto& image : images) {
    require(image.type() == CV_32FC3 || (!floats && image.type() == CV_8UC3), "invalid type of an image");
    cv::Mat pixels;
    image.copyTo(pixels);
    check_finite_range(pixels);
  }
}

}  // namespace rbcv
