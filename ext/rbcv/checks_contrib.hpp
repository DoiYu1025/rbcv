// Like checks.hpp, for the modules of opencv_contrib. Only generated_contrib.cpp includes it.
#pragma once
#include <cstring>
#include <fstream>
#include <set>
#include <sstream>
#include <typeinfo>
#include "generated.hpp"

namespace rbcv {

inline void check_picture_size(cv::Size size) {
  require(size.width > 0 && size.height > 0 && size.width < 1 << 14 && size.height < 1 << 14, "the size of the picture is out of range");
}

inline void check_mask(const cv::Mat& image, const cv::Mat& mask) {
  require(mask.empty() || (mask.size() == image.size() && mask.type() == CV_8UC1),
          "the mask must be CV_8UC1 and as large as the image");
}

// The fuzzy transform divides by the radius of the kernel, and reads around the image as far as its size.
inline void check_fuzzy(const cv::Mat& matrix, const cv::Mat& kernel) {
  require(!matrix.empty() && matrix.dims <= 2, "the image is empty");
  require(kernel.dims <= 2 && kernel.rows >= 3 && kernel.cols >= 3 && kernel.rows % 2 == 1 && kernel.cols % 2 == 1,
          "the size of the kernel must be odd and at least 3");
}

inline void check_line_matches(size_t queries, size_t trains, const std::vector<cv::DMatch>& matches,
                               const std::vector<char>& mask) {
  require(mask.size() == matches.size(), "matches_mask must have the shape of the matches");
  check_matches(std::vector<std::vector<cv::DMatch>>{matches}, {}, queries, trains);
}

inline void check_all_finite(const cv::Mat& m) {
  require(!m.empty() && cv::checkRange(m.reshape(1), true, nullptr, -1e6, 1e6), "the numbers must be finite and less than 1e6");
}

#ifdef RBCV_ML
// Twice the number of neurons must fit into an int. Otherwise OpenCV writes before the memory that it gets.
inline void check_layer_sizes(const cv::Mat& sizes) {
  require(cv::checkRange(sizes, true, nullptr, 0, 1 << 24), "a layer can have up to 2^24 neurons");
}
// The number of clusters can be set after the training.
inline void check_em(const cv::ml::EM& em) {
  check(em.isTrained() && em.getMeans().rows == em.getClustersNumber(), "the model is not trained for clusters_number");
}
#endif

#ifdef RBCV_ML
inline void check_samples(const cv::Mat& samples) {
  require(samples.dims <= 2 && samples.channels() == 1 && !samples.empty(), "the samples must be a matrix with one channel");
}
#endif

#ifdef RBCV_ML
inline void check_sample_index(const cv::Mat& index) {
  require(index.empty() || (index.checkVector(1, CV_32S) > 0 && index.isContinuous()), "the indices must be a list of the type CV_32S");
}
#endif

#ifdef RBCV_OPTFLOW
inline void check_simple_flow(const cv::Mat& from, const cv::Mat& to, int layers, std::initializer_list<int> windows) {
  require(from.type() == CV_8UC3 && to.type() == CV_8UC3 && from.size() == to.size(), "the images must be CV_8UC3 of the same size");
  require(layers > 0 && layers <= 16, "there must be 1 to 16 layers");
  for (int window : windows) require(window > 0 && window <= 50, "a window or max_flow must be 1 to 50");
}

// It fills the image from the k nearest points that it found again, and crashes if it found fewer.
inline void check_sparse_to_dense(const cv::Mat& from, const cv::Mat& to, int step, int k) {
  require(from.depth() == CV_8U && from.type() == to.type() && from.size() == to.size() && !from.empty() && from.dims == 2 &&
              (from.channels() == 1 || from.channels() == 3),
          "the images must be CV_8UC1 or CV_8UC3 and have the same size");
  require(step > 1 && k > 3 && k < SHRT_MAX, "grid_step must be more than 1, and k more than 3");
  while ((from.cols / step) * (from.rows / step) > SHRT_MAX) step *= 2;
  std::vector<cv::Point2f> points, next;
  for (int y = 0; y < from.rows; y += step)
    for (int x = 0; x < from.cols; x += step) points.emplace_back(x, y);
  std::vector<uchar> status;
  without_gvl([&] {
    cv::Mat a = from, b = to;
    if (from.channels() == 3) {
      cv::cvtColor(from, a, cv::COLOR_BGR2GRAY);
      cv::cvtColor(to, b, cv::COLOR_BGR2GRAY);
    }
    cv::calcOpticalFlowPyrLK(a, b, points, next, status, cv::noArray(), cv::Size(21, 21));
  });
  check(std::count_if(status.begin(), status.end(), [](uchar found) { return found != 0; }) >= k,
        "fewer than k points were found again: use a smaller k or grid_step");
}
#endif

#ifdef RBCV_OPTFLOW
inline void check_rlof_images(const cv::Mat& a, const cv::Mat& b, const cv::Ptr<cv::optflow::RLOFOpticalFlowParameter>& settings) {
  require(a.depth() == CV_8U && a.dims == 2 && !a.empty() && a.type() == b.type() && a.size() == b.size() &&
              (a.channels() == 1 || a.channels() == 3),
          "the images must be CV_8UC1 or CV_8UC3 and have the same size");
  // The global motion comes from a grid of 40x30 points. OpenCV never finishes when their distance is 0.
  auto used = settings ? settings : cv::makePtr<cv::optflow::RLOFOpticalFlowParameter>();
  if (!used->getUseGlobalMotionPrior()) return;
  check(a.cols >= 40 && a.rows >= 30, "use_global_motion_prior needs images of at least 40x30");
  float percent = used->getGlobalMotionRansacThreshold();
  check(percent >= 0 && percent < 100, "global_motion_ransac_threshold must be 0 or more and less than 100");
}

// With points in a column, OpenCV writes the result to other memory than it returns: use a row. Returns the number of rows.
inline int rlof_points(cv::Mat& points, cv::Mat& next) {
  int count = points.checkVector(2, CV_32F, true), rows = points.dims == 2 ? points.rows : 0;
  // OpenCV adds the size of the window to the points as int. The sum of points far away is negative on ARM.
  auto near = [](const cv::Mat& list) { return cv::checkRange(list, true, nullptr, -(1 << 24), 1 << 24); };
  require(near(points) && (next.depth() != CV_32F || near(next)), "the points are too far away");
  if (count <= 0 || rows <= 1) return 0;
  points = points.reshape(2, 1);
  if (next.checkVector(2, CV_32F, true) == count) next = next.reshape(2, 1);
  return count;
}
#endif

int check_contrib_flow(cv::SparseOpticalFlow& flow, const cv::Mat& a, const cv::Mat& b, cv::Mat& points, cv::Mat& next) {
#ifdef RBCV_OPTFLOW
  if (auto* rlof = dynamic_cast<cv::optflow::SparseRLOFOpticalFlow*>(&flow)) {
    check_rlof_images(a, b, rlof->getRLOFOpticalFlowParameter());
    return rlof_points(points, next);
  }
#endif
  return 0;
}

// DenseRLOFOpticalFlow fills the image from the k nearest points that it found again, and crashes if it found fewer.
void check_contrib_flow(cv::DenseOpticalFlow& flow, const cv::Mat& a, const cv::Mat& b) {
#ifdef RBCV_OPTFLOW
  using namespace cv::optflow;
  std::string kind = typeid(flow).name();
  if (kind.find("optflow") == std::string::npos) return;
  require(!a.empty() && a.dims == 2 && a.type() == b.type() && a.size() == b.size(), "the images must have the same size and type");
  if (kind.find("SimpleFlow") != std::string::npos) check_simple_flow(a, b, 1, {});
  if (kind.find("SparseToDense") != std::string::npos) check_sparse_to_dense(a, b, 8, 128);
  if (auto* tvl1 = dynamic_cast<DualTVL1OpticalFlow*>(&flow)) {
    for (int count : {tvl1->getWarpingsNumber(), tvl1->getInnerIterations(), tvl1->getOuterIterations(), tvl1->getScalesNumber()})
      require(count > 0 && count <= 1000, "a number of scales, warpings or iterations must be 1 to 1000");
  }
  auto* rlof = dynamic_cast<DenseRLOFOpticalFlow*>(&flow);
  if (!rlof) return;
  auto step = rlof->getGridStep();
  require(step.width > 0 && step.height > 0 && step.width < 1 << 15 && step.height < 1 << 15, "the grid step must be positive");
  check_rlof_images(a, b, rlof->getRLOFOpticalFlowParameter());
  int interpolation = rlof->getInterpolation();
  float threshold = rlof->getForwardBackward();
  if (interpolation == INTERP_GEO || (threshold <= 0 && step == cv::Size(1, 1))) return;
  require(rlof->getEPICLambda() >= 0 && rlof->getEPICLambda() <= 1000, "epic_lambda must be 0 to 1000");
  int k = interpolation == INTERP_RIC ? 32 : rlof->getEPICK();
  require(k > 0 && k < SHRT_MAX, "epic_k must be positive");
  std::vector<cv::Point2f> points, next;
  for (int y = step.height / 2; y < a.rows - step.height / 2; y += step.height)
    for (int x = step.width / 2; x < a.cols - step.width / 2; x += step.width) points.emplace_back(x, y);
  require(points.size() < SHRT_MAX, "the grid step is too small for the image");
  size_t found = points.size();
  if (threshold > 0 && found >= static_cast<size_t>(k)) {
    std::vector<uchar> status;
    std::vector<float> errors;
    without_gvl([&] { calcOpticalFlowSparseRLOF(a, b, points, next, status, errors, rlof->getRLOFOpticalFlowParameter(), threshold); });
    found = std::count_if(errors.begin(), errors.end(), [&](float error) { return error * error < threshold * threshold; });
  }
  check(found >= static_cast<size_t>(k), "too few points were found again for epic_k: use a smaller k or grid step, or INTERP_GEO");
#endif
}

bool is_upgraded(cv::Tracker& tracker) {
  return std::strstr(typeid(tracker).name(), "LegacyTrackerWrapper");
}

#ifdef RBCV_TRACKING
// A tracker whose state another object now changes, such as a MultiTracker.
constexpr int LEGACY_TRACKER_GIVEN = -1;

inline void check_legacy_box(const cv::Mat& image, const cv::Rect2d& box) {
  require(!image.empty() && image.dims == 2 && image.depth() == CV_8U && image.rows < 1 << 15 && image.cols < 1 << 15,
          "the image must have 8-bit numbers, and at most 32767 rows and columns");
  require(box.x >= 0 && box.y >= 0 && box.width >= 4 && box.height >= 4 && box.x + box.width <= image.cols &&
              box.y + box.height <= image.rows,
          "the box must be inside the image, and at least 4x4");
}

inline void check_legacy_tracker(cv::legacy::Tracker& tracker, int state, const cv::Mat& image, const cv::Rect2d& box) {
  check(state != LEGACY_TRACKER_GIVEN, "the tracker belongs to another object now");
  check(!state, "init has been called already");
  check_legacy_box(image, box);
}
#endif

void check_contrib_tracker(cv::Tracker& tracker, const cv::Mat& image, const cv::Rect& box) {
#ifdef RBCV_TRACKING
  if (is_upgraded(tracker)) check_legacy_box(image, box);
  if (!dynamic_cast<cv::tracking::TrackerKCF*>(&tracker) && !dynamic_cast<cv::tracking::TrackerCSRT*>(&tracker)) return;
  require(box.width > 0 && box.height > 0 && box.width < 1 << 15 && box.height < 1 << 15 && box.x > -(1 << 15) && box.y > -(1 << 15) &&
              !(box & cv::Rect({}, image.size())).empty(),
          "the box must not be empty, and must reach into the image");
#endif
}

#ifdef RBCV_FACE
// FacemarkLBF reads a gray image of bytes in the area around the face, also if nothing of it is in the image.
inline void check_facemark_faces(const cv::face::Facemark& facemark, const cv::Mat& image, const std::vector<cv::Rect>& faces) {
  if (!dynamic_cast<const cv::face::FacemarkLBF*>(&facemark)) return;
  require(image.depth() == CV_8U, "the image must have the depth CV_8U");
  for (auto& face : faces) {
    require(face.width > 0 && face.height > 0, "a face is empty");
    auto length = [](double start, int size, int limit) {
      return std::min(limit - 1., start + size + size / 2) - std::max(0., start - size / 2);
    };
    require(length(face.x, face.width, image.cols) >= 1 && length(face.y, face.height, image.rows) >= 1,
            "the faces must be in the image");
  }
}
#endif

#ifdef RBCV_TEXT
inline void check_regions(const cv::Mat& image, const std::vector<std::vector<cv::Point>>& regions) {
  require(!image.empty() && image.type() == CV_8UC1, "the channel must be CV_8UC1");
  for (auto& region : regions) {
    require(!region.empty(), "a region is empty");
    for (auto& p : region) require(p.inside({{}, image.size()}), "the regions must be in the image");
  }
}

// OpenCV follows the gradient from every edge. Without a gradient, the next position is NaN. On x86, that is outside the
// image as int, but on ARM it is 0, and OpenCV never returns. The steps are the same as in detectTextSWT.
inline void check_stroke_width(const cv::Mat& image) {
#ifdef __aarch64__
  if (image.type() != CV_8UC3 || image.empty()) return;
  bool endless = false;
  without_gvl([&] {
    cv::Mat grey, edges, smooth, x, y;
    cv::cvtColor(image, grey, cv::COLOR_BGR2GRAY);
    cv::Canny(grey, edges, 175, 320, 3);
    grey.convertTo(smooth, CV_32FC1, 1. / 255.);
    cv::GaussianBlur(smooth, smooth, {5, 5}, 0);
    cv::Scharr(smooth, x, -1, 1, 0);
    cv::Scharr(smooth, y, -1, 0, 1);
    cv::GaussianBlur(x, x, {3, 3}, 0);
    cv::GaussianBlur(y, y, {3, 3}, 0);
    for (int row = 0; row < edges.rows; ++row)
      for (int column = 0; column < edges.cols; ++column) {
        float dx = x.at<float>(row, column), dy = y.at<float>(row, column);
        endless = endless || (edges.at<uchar>(row, column) && !(dx * dx + dy * dy > 0));
      }
  });
  check(!endless, "an edge has no direction, and OpenCV cannot look for text in such an image on this processor");
#endif
}
#endif

#ifdef RBCV_SURFACE_MATCHING
inline void check_point_cloud(const cv::Mat& cloud) {
  require(cloud.type() == CV_32FC1 && cloud.dims == 2 && (cloud.cols == 3 || cloud.cols == 6) && cloud.rows > 0,
          "the points must be a CV_32FC1 matrix with 3 or 6 columns");
  check_all_finite(cloud);
}

inline void check_oriented_cloud(const cv::Mat& cloud) {
  require(cloud.cols == 6, "the points need normals: 6 columns of the type CV_32FC1");
  check_point_cloud(cloud);
}

// OpenCV sorts the points into cells by these ranges, or by their own. An axis without extent has no cells.
inline void check_ranges(const cv::Mat& cloud, const std::vector<cv::Vec2f>& ranges) {
  for (int axis = 0; axis < 3; ++axis) {
    double low, high;
    cv::minMaxLoc(cloud.col(axis), &low, &high);
    if (!ranges.empty()) {
      require(ranges[axis][0] <= low && ranges[axis][1] >= high && ranges[axis][1] < 1e6 && ranges[axis][0] > -1e6,
              "the ranges must contain all points");
      low = ranges[axis][0], high = ranges[axis][1];
    }
    require(high - low > 1e-6, "the points must not lie in a plane parallel to two axes");
  }
}

inline void check_registration_clouds(const cv::Mat& from, const cv::Mat& to, int levels) {
  check_oriented_cloud(from);
  check_oriented_cloud(to);
  int least = std::max(6, 1 << ((levels ? levels : 6) - 1));
  require(from.rows >= least && to.rows >= least, "there are too few points for the number of levels");
  // OpenCV takes every nth point of both, where n follows from the number of the first.
  for (const auto& cloud : {from, to}) {
    cv::Mat points = cloud.colRange(0, 3), center;
    cv::reduce(points, center, 0, cv::REDUCE_AVG, CV_32F);
    require(cv::norm(points, cv::repeat(center, points.rows, 1), cv::NORM_INF) > 1e-6, "the points must differ");
  }
}

// OpenCV waits for the end of the header forever, and trusts the number of points.
inline void check_ply(const std::string& path) {
  std::ifstream file(path);
  check(file.is_open(), "cannot read the points", path);
  std::string line;
  // OpenCV may take another line than the last one.
  long long lines = 0, most = 0, least = INT_MAX;
  bool header = true;
  while (std::getline(file, line)) {
    if (header) {
      std::istringstream words(line);
      std::string element, name, count;
      if (words >> element >> name >> count && element == "element" && name == "vertex") {
        most = std::max(most, std::atoll(count.c_str()));
        least = std::min(least, std::atoll(count.c_str()));
      }
      header = line.compare(0, 10, "end_header") != 0;
    } else {
      ++lines;
    }
  }
  check(!header && least > 0 && most > 0 && most <= lines && most < INT_MAX, "the file is no PLY file with points", path);
}

struct PPFDetector : cv::ppf_match_3d::PPF3DDetector {
  static double step(PPF3DDetector& detector) { return detector.*(&PPFDetector::sampling_step_relative); }
  // match counts angles in a list that has no place for the largest difference, that of pi and -pi.
  static void fix_angles(PPF3DDetector& detector) {
    cv::Mat angles = (detector.*(&PPFDetector::ppf)).col(4);
    cv::min(angles, 3.141592F, angles);
    cv::max(angles, -3.141592F, angles);
  }
};
#endif

#ifdef RBCV_IMG_HASH
// The kernel has 4 * alpha ** scale pixels to each side.
inline void check_marr_hildreth(float alpha, float scale) {
  require(alpha > 0 && alpha <= 1000 && std::abs(scale) <= 100, "alpha must be positive, and scale a small number");
  float side = 4 * std::pow(alpha, scale);
  require(side >= 1 && side <= 256, "4 * alpha ** scale must be 1 to 256");
}
#endif

#ifdef RBCV_XPHOTO
// OpenCV trusts the numbers in the file, and silently uses its own model when it cannot open the file.
inline void check_white_balance_model(const std::string& path) {
  if (path.empty()) return;
  check_matrix_file(path);
  cv::FileStorage file(path, cv::FileStorage::READ);
  const char* message = "cannot read the model";
  check(file.isOpened(), message, path);
  double trees = file["num_trees"], leaves = file["num_tree_nodes"];
  check(trees >= 1 && trees <= 1 << 16 && leaves >= 2 && leaves <= 1 << 16 && std::exp2(std::round(std::log2(leaves))) == leaves &&
            trees == std::floor(trees),
        message, path);
  // Each tree is made for 4 features and 2 colors.
  auto numbers = [&](const char* name, int type, double count) {
    cv::Mat numbers;
    check(file[name].isMap(), message, path);
    file[name] >> numbers;
    check(numbers.type() == type && numbers.isContinuous() && static_cast<double>(numbers.total()) >= 8 * trees * count, message, path);
    return numbers;
  };
  cv::Mat features = numbers("feature_idx", CV_8UC1, leaves - 1);
  numbers("thresh_vals", CV_32FC1, leaves - 1);
  numbers("leaf_vals", CV_32FC1, leaves);
  check(cv::countNonZero(features > 1) == 0, message, path);
}

// OpenCV shrinks images larger than 800x600 to fill the hole, and copies blocks of whole pixels back. Unless the size
// is a multiple of the factor, the last blocks reach out of the image. So this mirrors the image to such a size.
inline void fit_shift_map(cv::Mat& image, cv::Mat& mask) {
  bool wide = image.cols >= image.rows;
  int sides[] = {std::max(image.rows, image.cols), std::min(image.rows, image.cols)}, bases[] = {800, 600};
  double ratios[] = {sides[0] / 800.0, sides[1] / 600.0};
  int exact = ratios[0] <= ratios[1] ? 0 : 1, factor = cvCeil(ratios[exact]);
  if (factor <= 1) return;
  require(sides[0] < 1 << 15, "the image is too large");
  sides[exact] = bases[exact] * factor;
  sides[1 - exact] = std::max((sides[1 - exact] + factor - 1) / factor, bases[1 - exact]) * factor;
  int bottom = sides[wide ? 1 : 0] - image.rows, right = sides[wide ? 0 : 1] - image.cols;
  cv::Mat small;
  cv::copyMakeBorder(image, image, 0, bottom, 0, right, cv::BORDER_REFLECT);
  cv::copyMakeBorder(mask, mask, 0, bottom, 0, right, cv::BORDER_REFLECT);
  cv::resize(mask, small, mask.size() / factor, 0, 0, cv::INTER_NEAREST);
  check(cv::countNonZero(small) < static_cast<int>(small.total()), "the hole is too small for INPAINT_SHIFTMAP in an image of this size");
}
#endif

#ifdef RBCV_XIMGPROC
// Strategies of SelectiveSearchSegmentation keep what they computed for the image with the same number. OpenCV
// counts from 0 in every call of process, so they would use the data of an old image, and read past its end.
// Without a number they compute it again.
class FreshStrategy final : public cv::ximgproc::segmentation::SelectiveSearchSegmentationStrategy {
public:
  using Strategy = cv::ximgproc::segmentation::SelectiveSearchSegmentationStrategy;
  explicit FreshStrategy(cv::Ptr<Strategy> strategy) : strategy_(std::move(strategy)) {}
  void setImage(cv::InputArray image, cv::InputArray regions, cv::InputArray sizes, int) override {
    strategy_->setImage(image, regions, sizes, -1);
  }
  // OpenCV sorts by this, and sorting NaN can read past the end.
  float get(int r1, int r2) override {
    float score = strategy_->get(r1, r2);
    return std::isnan(score) ? 0 : score;
  }
  void merge(int r1, int r2) override { strategy_->merge(r1, r2); }

private:
  cv::Ptr<Strategy> strategy_;
};
// The strategies that the methods switch_to_... make cannot be replaced. The states say whether they are in use,
// have seen an image, and would now see another one.
enum { SEARCH_SWITCHED = 1, SEARCH_PROCESSED, SEARCH_CHANGED };

// OpenCV trusts the numbers in the file. Returns the size of the patches.
inline int check_edge_model(const std::string& path) {
  cv::FileStorage file(path, cv::FileStorage::READ);
  const char* message = "cannot read the model";
  check(file.isOpened(), message, path);
  auto option = [&](const char* name) {
    int value = file["options"][name];
    check(value >= 0 && value <= 1024, message, path);
    return value;
  };
  auto numbers = [&](const char* name) {
    std::vector<double> all, some;
    for (const auto& tree : file[name]) {
      check(tree.isSeq(), message, path);
      tree >> some;
      all.insert(all.end(), some.begin(), some.end());
    }
    return all;
  };
  int stride = option("stride"), shrink = option("shrinkNumber"), patch = option("patchSize"), inner = option("patchInnerSize"),
      trees = option("numberOfTrees"), used = option("numberOfTreesToEvaluate"), grid = option("selfsimilarityGridSize"),
      bins = option("numberOfGradientOrientations");
  for (const char* name : {"gradientSmoothingRadius", "regFeatureSmoothingRadius", "ssFeatureSmoothingRadius", "gradientNormalizationRadius"})
    option(name);
  check(stride && shrink && patch && inner && trees && used && grid && bins && inner <= patch && patch % shrink == 0 &&
            stride % shrink == 0 && grid <= 16 && bins <= 64,
        message, path);
  auto childs = numbers("childs"), features = numbers("featureIds"), thresholds = numbers("thresholds"),
       bounds = numbers("edgeBoundaries"), edges = numbers("edgeBins");
  size_t nodes = childs.size() / trees;
  check(nodes && childs.size() == nodes * trees && features.size() == childs.size() && thresholds.size() == childs.size() &&
            bounds.size() > childs.size(),
        message, path);
  int channels = 2 * (bins + 1) + 3, cells = grid * grid, side = patch / shrink;
  double all_features = (side * side + cells * (cells - 1) / 2.0) * channels;
  for (size_t i = 0; i < childs.size(); ++i) {
    // The children come after their parent, so that every path ends.
    check(childs[i] == 0 || (childs[i] - 1 > static_cast<double>(i % nodes) && childs[i] < static_cast<double>(nodes)), message, path);
    check(features[i] >= 0 && features[i] < all_features, message, path);
  }
  for (double bound : bounds) check(bound >= 0 && bound <= static_cast<double>(edges.size()), message, path);
  for (double edge : edges) check(edge >= 0 && edge < static_cast<double>(inner) * inner * channels, message, path);
  return patch;
}

inline void check_edge_boxes(cv::ximgproc::EdgeBoxes& boxes, const cv::Mat& edges, const cv::Mat& orientation) {
  require(edges.type() == CV_32FC1 && orientation.type() == CV_32FC1 && edges.dims == 2 && edges.size() == orientation.size(),
          "the edges and the orientation must have the type CV_32FC1 and the same size");
  require(edges.rows >= 5 && edges.cols >= 5 && edges.rows < 10000 && edges.cols < 10000, "the size of the edges must be 5 to 9999");
  check_all_finite(edges);
  check_all_finite(orientation);
  check(boxes.getAlpha() >= 0.1F && boxes.getAlpha() <= 0.95F, "alpha must be 0.1 to 0.95");
  check(boxes.getBeta() >= 0.01F && boxes.getBeta() <= 1, "beta must be 0.01 to 1");
  check(boxes.getEta() > 0 && boxes.getEta() <= 1, "eta must be more than 0, and at most 1");
  check(boxes.getMaxBoxes() > 0, "max_boxes must be positive");
  check(boxes.getMaxAspectRatio() >= 1 && boxes.getMaxAspectRatio() <= 100, "max_aspect_ratio must be 1 to 100");
  check(boxes.getMinBoxArea() >= 1 && boxes.getMinBoxArea() < 1e8F, "min_box_area must be at least 1");
  check(boxes.getEdgeMergeThr() <= 100, "edge_merge_thr must be at most 100");
  for (float number : {boxes.getMinScore(), boxes.getEdgeMinMag(), boxes.getClusterMinMag(), boxes.getGamma(), boxes.getKappa()})
    check(std::abs(number) < 1e6F, "the settings must be finite");
}
#endif

#ifdef RBCV_BGSEGM
// The object turns until its next step stays inside. It never does if there is too little room for a step.
inline void check_sequence(const cv::Mat& background, const cv::Mat& object, double amplitude, double wavelength,
                           double wavespeed, double objspeed) {
  int room = std::min(background.rows - object.rows, background.cols - object.cols);
  require(!object.empty() && room > 0, "the object must be smaller than the background");
  for (double number : {amplitude, wavelength, wavespeed, objspeed})
    require(std::abs(number) < 1e6, "the numbers must be finite and less than 1e6");
  require(wavelength != 0, "the wavelength must not be 0");
  require(std::abs(objspeed) * 4 <= room, "the object is too fast for the background");
}
#endif

#ifdef RBCV_FACE
inline void check_lbph(int radius, int neighbors, int grid_x, int grid_y) {
  require(radius > 0 && radius <= 256 && neighbors > 0 && neighbors <= 16 && grid_x > 0 && grid_y > 0 && grid_x <= 256 && grid_y <= 256,
          "the radius, the neighbors or the grid is out of range");
}

inline void check_lbph(cv::face::FaceRecognizer& recognizer, const std::vector<cv::Mat>& images) {
  auto* lbph = dynamic_cast<cv::face::LBPHFaceRecognizer*>(&recognizer);
  if (!lbph) return;
  check_lbph(lbph->getRadius(), lbph->getNeighbors(), lbph->getGridX(), lbph->getGridY());
  for (auto& image : images)
    require(image.dims == 2 && image.channels() == 1 && image.cols - 2 * lbph->getRadius() >= lbph->getGridX() &&
                image.rows - 2 * lbph->getRadius() >= lbph->getGridY(),
            "the images must have one channel and be larger than the grid and the radius");
}
#endif

#ifdef RBCV_LINE_DESCRIPTOR
inline void check_lines_image(const cv::Mat& image, const cv::Mat& mask) {
  require(image.depth() == CV_8U && (image.channels() == 1 || image.channels() == 3) && image.rows >= 16 && image.cols >= 16 &&
              image.rows < 1 << 14 && image.cols < 1 << 14,
          "the image must be CV_8UC1 or CV_8UC3 and at least 16x16");
  check_mask(image, mask);
}

// OpenCV keeps the pixels of edges in arrays of a fifth of the pixels, and writes past their ends when an image has more, as
// a chessboard with small squares does. This follows the edges in the same way as EDLineDetector::EdgeDrawing, and counts.
// Returns false where OpenCV stops because there is no edge.
inline bool check_edges(const cv::Mat& image) {
  constexpr int up = 1, right = 2, down = 3, left = 4;
  const char* message = "the image has too many edges for its size; blur it, or add a border";
  const int width = image.cols, height = image.rows;
  const size_t room = image.total() / 5, most_edges = room / 20;
  cv::Mat dx, dy, sum, strength, vertical;
  cv::Sobel(image, dx, CV_16SC1, 1, 0, 3);
  cv::Sobel(image, dy, CV_16SC1, 0, 1, 3);
  dx = cv::abs(dx);
  dy = cv::abs(dy);
  cv::add(dy, dx, sum);
  cv::threshold(sum, strength, 81, 255, cv::THRESH_TOZERO);
  strength = strength / 4;
  cv::compare(dx, dy, vertical, cv::CMP_GE);
  auto at = [&](int x, int y) { return strength.at<short>(y, x); };
  // OpenCV compares only the lower 8 bits here.
  auto low = [&](int x, int y) { return static_cast<uchar>(at(x, y)); };

  std::vector<cv::Point> anchors;
  for (int x = 1; x < width - 1; x += 2) {
    for (int y = 1; y < height - 1; y += 2) {
      int i = vertical.at<uchar>(y, x) ? 1 : 0, j = 1 - i;
      if (at(x, y) >= at(x - i, y - j) + 8 && at(x, y) >= at(x + i, y + j) + 8) anchors.emplace_back(x, y);
    }
  }
  check(anchors.size() <= room, message);

  cv::Mat seen = cv::Mat::zeros(image.size(), CV_8U);
  size_t first = 0, second = 0, edges = 0;
  cv::Point last;
  auto walk = [&](cv::Point p, int direction, size_t& count) {
    while (at(p.x, p.y) > 0 && !seen.at<uchar>(p)) {
      seen.at<uchar>(p) = 1;
      if (first >= room) break;  // OpenCV looks at the first array for both
      check(count < room, message);
      ++count;
      bool sideways = !vertical.at<uchar>(p);
      if (sideways && (direction == up || direction == down)) direction = p.x > last.x ? right : left;
      else if (!sideways && (direction == right || direction == left)) direction = p.y > last.y ? down : up;
      last = p;
      int step = direction == right || direction == down ? 1 : -1;
      if (sideways) {
        if (p.x == (step > 0 ? width - 1 : 0) || p.y == 0 || p.y == height - 1) break;
        p.x += step;
        int a = low(p.x, p.y - 1), b = low(p.x, p.y), c = low(p.x, p.y + 1);
        if (a >= b && a >= c) --p.y;
        else if (c >= b && c >= a) ++p.y;
      } else {
        if (p.y == (step > 0 ? height - 1 : 0) || p.x == 0 || p.x == width - 1) break;
        p.y += step;
        int a = low(p.x + 1, p.y), b = low(p.x, p.y), c = low(p.x - 1, p.y);
        if (a >= b && a >= c) ++p.x;
        else if (c >= b && c >= a) --p.x;
      }
    }
  };
  for (cv::Point anchor : anchors) {
    if (seen.at<uchar>(anchor)) continue;
    check(edges < most_edges, message);
    size_t first_start = first, second_start = second;
    bool sideways = !vertical.at<uchar>(anchor);
    walk(anchor, sideways ? right : down, first);
    seen.at<uchar>(anchor) = 0;
    walk(anchor, sideways ? left : up, second);
    if (first - first_start + second - second_start < 16) {
      first = first_start;
      second = second_start;
    } else {
      ++edges;
    }
  }
  check(edges < most_edges, message);
  return first > 0 && second > 0;
}

inline void check_octave_edges(const cv::Mat& source, int octaves) {
  cv::Mat image = source.clone(), blurred;
  if (image.channels() != 1) cv::cvtColor(source, image, cv::COLOR_BGR2GRAY);
  float before = 0, now = 1;
  for (int i = 0; i < octaves; ++i) {
    cv::GaussianBlur(image, blurred, cv::Size(5, 5), std::sqrt(now - before));
    if (!check_edges(blurred)) return;
    cv::resize(blurred, image, cv::Size(), 1.f / std::sqrt(2.0), 1.f / std::sqrt(2.0), cv::INTER_LINEAR_EXACT);
    before = now;
    now *= 2;
  }
}

inline void check_line_settings(cv::line_descriptor::BinaryDescriptor& d) {
  require(d.getNumOfOctaves() > 0 && d.getNumOfOctaves() <= 8 && d.getReductionRatio() > 0 && d.getReductionRatio() <= 8 &&
              d.getWidthOfBand() > 0 && d.getWidthOfBand() <= 100,
          "the number of octaves, the reduction ratio or the width of the bands is out of range");
  d.setWidthOfBand(d.getWidthOfBand());  // only this makes room for the octaves, which read may have changed
}

inline void check_key_lines(const cv::Mat& image, const std::vector<cv::line_descriptor::KeyLine>& lines) {
  check_lines_image(image, {});
  require(!lines.empty() && lines.size() < 1 << 15, "there must be 1 to 32767 lines");
  std::set<std::pair<int, int>> seen;
  for (auto& line : lines) {
    require(line.class_id >= 0 && line.class_id < 1 << 15 && line.octave >= 0 && line.octave < 16,
            "class_id or octave of a line is out of range");
    require(seen.insert({line.class_id, line.octave}).second, "two lines have the same class_id and octave");
    require(line.numOfPixels > 0 && line.numOfPixels < 1 << 14, "num_of_pixels of a line is out of range");
    for (float number : {line.sPointInOctaveX, line.sPointInOctaveY, line.ePointInOctaveX, line.ePointInOctaveY, line.angle})
      require(std::abs(number) < 1 << 14, "a line is outside the image");
  }
}

inline void check_line_descriptors(const cv::Mat& query, const cv::Mat& train, int k, const cv::Mat& mask) {
  for (auto* m : {&query, &train})
    require(m->type() == CV_8UC1 && m->cols == 32 && m->rows > 0 && m->isContinuous(),
            "the descriptors must be CV_8UC1 with 32 columns");
  require(k > 0 && k <= train.rows, "k must be positive and not exceed the number of train_descriptors");
  require(mask.empty() || (mask.type() == CV_8UC1 && mask.rows == query.rows && mask.cols == 1),
          "the mask must be CV_8UC1 with one row per query and one column");
}
#endif

#ifdef RBCV_RGBD
// The parameters of KinFu, LargeKinfu and ColoredKinFu are three types with the same members.
template <typename P>
void check_kinfu(const P& p) {
  require(p.frameSize.width >= 64 && p.frameSize.height >= 64 && p.frameSize.width < 1 << 14 && p.frameSize.height < 1 << 14,
          "frame_size must be between 64x64 and 16383x16383");
  require(cv::checkRange(p.intr, true, nullptr, -1e6, 1e6) && p.intr(0, 0) > 0 && p.intr(1, 1) > 0,
          "the focal lengths in intr must be positive");
  require(p.depthFactor > 0 && p.depthFactor < 1e9 && p.truncateThreshold >= 0 && p.truncateThreshold < 1e6,
          "depth_factor must be positive, and truncate_threshold not negative");
  require(!p.icpIterations.empty() && p.icpIterations.size() <= 8, "icp_iterations must have 1 to 8 numbers");
  for (int count : p.icpIterations) require(count >= 0 && count <= 1000, "icp_iterations must be 0 to 1000");
}

inline void check_volume(const cv::Vec3i& dims, float voxel, const cv::Matx44f& pose, float distance, int weight, float step) {
  for (int n : dims.val) require(n > 0 && n <= 1024, "the numbers of voxels must be 1 to 1024");
  require(voxel > 0 && voxel < 1e3 && distance > 0 && distance < 1e3 && step > 1e-3 && step < 1e3 && weight > 0 && weight <= 255,
          "the size of a voxel, the truncation distance, the raycast step or the maximal weight is out of range");
  require(cv::checkRange(pose, true, nullptr, -1e6, 1e6) && std::abs(cv::determinant(pose)) > 1e-6, "the pose is not a transformation");
}

inline void check_depth_image(const cv::Mat& depth) {
  require(depth.dims == 2 && depth.channels() == 1 && !depth.empty(), "the depth must have one channel");
}

inline void check_modality(const cv::String& name, const cv::Mat& source, const cv::Mat& mask) {
  require(source.type() == (name == "DepthNormal" ? CV_16UC1 : CV_8UC3),
          "the source must be CV_8UC3 for a ColorGradient, and CV_16UC1 for a DepthNormal");
  require(source.rows >= 16 && source.cols >= 16, "the source must be at least 16x16");
  check_mask(source, mask);
}

inline void check_linemod_sources(const cv::linemod::Detector& detector, const std::vector<cv::Mat>& sources,
                                  const std::vector<cv::Mat>& masks) {
  auto& modalities = detector.getModalities();
  require(!modalities.empty() && sources.size() == modalities.size(), "there must be one source for each modality");
  for (size_t i = 0; i < sources.size(); ++i) {
    require(sources[i].size() == sources[0].size(), "the sources must have the same size");
    size_t features = 63;  // read can set any number
    if (auto* color = dynamic_cast<const cv::linemod::ColorGradient*>(modalities[i].get())) features = color->num_features;
    if (auto* depth = dynamic_cast<const cv::linemod::DepthNormal*>(modalities[i].get())) features = depth->num_features;
    require(features > 0 && features <= 63 && features >> (std::clamp(detector.pyramidLevels(), 1, 8) - 1) > 0,
            "num_features of a modality must be 1 to 63, and at least 1 when each level halves it");
    check_modality(modalities[i]->name(), sources[i], masks.empty() ? cv::Mat() : masks[std::min(i, masks.size() - 1)]);
  }
  int levels = detector.pyramidLevels();
  require(levels > 0 && levels <= 8 && std::min(sources[0].rows, sources[0].cols) >> (levels - 1) >= 8,
          "the sources are too small for the levels");
}

inline void check_template(const cv::linemod::Template& t) {
  require(t.width >= 0 && t.height >= 0 && t.width < 1 << 15 && t.height < 1 << 15 && t.features.size() <= 63,
          "a template has a wrong size or more than 63 features");
  for (auto& f : t.features)
    require(f.label >= 0 && f.label < 8 && f.x >= 0 && f.y >= 0 && f.x <= t.width && f.y <= t.height,
            "a feature is outside its template");
}

// OpenCV does not look whether the templates fit into the image.
inline void check_linemod(const cv::linemod::Detector& detector, const std::vector<cv::Mat>& sources,
                          const std::vector<cv::String>& ids, const std::vector<cv::Mat>& masks) {
  require(masks.empty() || masks.size() == sources.size(), "there must be one mask for each source");
  check_linemod_sources(detector, sources, masks);
  int levels = detector.pyramidLevels();
  cv::Size size = sources[0].size();
  std::vector<cv::Size> sizes;
  for (int l = 0; l < levels; ++l, size = size / 2) {
    int t = detector.getT(l);
    require(t > 0 && size.width % t == 0 && size.height % t == 0 && size.area() % 16 == 0,
            "the size of the sources must be a multiple of the sampling step of each level");
    sizes.push_back(size);
  }
  for (auto& id : ids.empty() ? detector.classIds() : ids)
    for (int i = 0; i < detector.numTemplates(id); ++i) {
      auto& templates = detector.getTemplates(id, i);
      size_t modalities = sources.size();
      require(templates.size() == modalities * levels, "a template does not fit the modalities");
      for (size_t j = 0; j < templates.size(); ++j) {
        check_template(templates[j]);
        auto& level = sizes[j / modalities];
        require(templates[j].width <= level.width && templates[j].height <= level.height,
                "the sources are too small for the templates");
      }
    }
}

// OpenCV passes it to printf with one String.
inline bool is_class_format(const std::string& format) {
  size_t at = format.find('%');
  return at != std::string::npos && format.compare(at, 2, "%s") == 0 && format.find('%', at + 1) == std::string::npos;
}
#endif

#ifdef RBCV_CCALIB
inline void check_calibration_points(const std::vector<cv::Mat>& objects, const std::vector<cv::Mat>& images) {
  require(!objects.empty() && objects.size() == images.size(), "there must be as many views of the image points");
  for (size_t i = 0; i < objects.size(); ++i) {
    auto &object = objects[i], &image = images[i];
    require(object.channels() == 3 && image.channels() == 2 && object.total() >= 4 && object.total() == image.total() &&
                object.depth() == image.depth() && object.depth() >= CV_32F,
            "each view needs 4 points or more, as many in 3D as in the image, of the type CV_32F or CV_64F");
    require(object.type() == objects[0].type() && object.size() == image.size(), "the views must have the same type and shape");
    check_all_finite(object);
    check_all_finite(image);
  }
}
#endif

#ifdef RBCV_RAPID
inline void check_control(int num, int len) {
  require(num > 0 && num < 1 << 16 && len > 0 && len < 1 << 12, "num or len is out of range");
}

inline void check_points(const cv::Mat& points, int channels = 2) {
  require(points.checkVector(channels, CV_32F) > 0 && points.isContinuous(), "the points must be CV_32F");
  check_all_finite(points);
}

inline void check_mesh(const cv::Mat& points, int channels, const cv::Mat& triangles) {
  check_points(points, channels);
  require(triangles.checkVector(3, CV_32S) > 0 && triangles.isContinuous(), "the triangles must have 3 indices of the type CV_32S");
  require(cv::checkRange(triangles.reshape(1), true, nullptr, 0, points.checkVector(channels)), "there is no such point");
}

inline void check_correspondencies(const cv::Mat& cols, const cv::Mat& locations) {
  require(cols.type() == CV_32S && cols.cols == 1 && locations.type() == CV_16SC2 && locations.rows == cols.rows,
          "the columns or the locations have a wrong type or size");
  require(cols.empty() || cv::checkRange(cols, true, nullptr, 0, locations.cols), "there is no such column");
}
#endif

#ifdef RBCV_XIMGPROC
inline void check_contour(const cv::Mat& points, int count) {
  require(points.checkVector(2) > 0 && (points.rows == 1 || points.cols == 1) && count > 0 && count < 1 << 24,
          "expected a list of points and a positive number");
  check_all_finite(points);
  require(cv::norm(points.reshape(2, static_cast<int>(points.total())), cv::Mat(static_cast<int>(points.total()), 1, points.type(),
          points.depth() == CV_32S ? cv::Scalar(points.at<cv::Vec2i>(0)[0], points.at<cv::Vec2i>(0)[1])
          : points.depth() == CV_32F ? cv::Scalar(points.at<cv::Vec2f>(0)[0], points.at<cv::Vec2f>(0)[1])
                                     : cv::Scalar(points.at<cv::Vec2d>(0)[0], points.at<cv::Vec2d>(0)[1]))) > 0,
          "all points are the same");
}

inline void check_seeds(int width, int height, int channels, int superpixels, int levels, int bins) {
  require(width >= 16 && height >= 16 && width < 1 << 14 && height < 1 << 14, "the size must be between 16x16 and 16383x16383");
  require(channels > 0 && channels <= 4 && bins > 0 && std::pow(bins, channels) <= 1 << 16, "too many channels or bins");
  require(levels > 0 && levels <= 16, "the number of levels must be 1 to 16");
  int rows = static_cast<int>(std::sqrt(static_cast<float>(std::max(superpixels, 10)) * height / width));
  require(superpixels > 0 && superpixels <= width * height / 4 && rows > 0 && rows * width / height > 0 && rows <= height / 2,
          "the number of superpixels does not fit the image");
}

inline void check_scan_segment(int width, int height, int superpixels, int slices) {
  int threads = slices > 0 ? slices : cv::getNumThreads();
  require(width >= 16 && height >= 16 && width < 1 << 14 && height < 1 << 14, "the size must be between 16x16 and 16383x16383");
  require(superpixels > 0 && superpixels <= width * height / 4, "the number of superpixels does not fit the image");
  require(threads <= std::min(width, height) / 4, "too many slices for the image");
}

inline void check_edge_drawing(const cv::ximgproc::EdgeDrawing::Params& p) {
  require(p.LineFitErrorThreshold > 0 && p.LineFitErrorThreshold < 1e6 && p.MaxDistanceBetweenTwoLines >= 0 &&
              p.MaxDistanceBetweenTwoLines < 1e6 && p.MaxErrorThreshold > 0 && p.MaxErrorThreshold < 1e6 && p.Sigma >= 0 && p.Sigma < 100,
          "the thresholds must be positive");
  require(p.ScanInterval > 0 && p.MinPathLength < 1 << 20 && p.MinLineLength < 1 << 20 && p.GradientThresholdValue < 1 << 16 &&
              p.AnchorThresholdValue < 1 << 16,
          "the interval must be positive, and the lengths and thresholds not too large");
}

inline void check_cost_map(const cv::Mat& map) {
  require(map.type() == CV_32FC1, "the cost map must be CV_32FC1");
  require(cv::checkRange(map, true, nullptr, 0, 1e6), "the costs must not be negative");
}

// It looks at the k nearest matches of each one, and reads outside its memory if there are fewer.
inline void check_interpolation(cv::ximgproc::SparseMatchInterpolator& interpolator, int k, const cv::Mat& from, const cv::Mat& to,
                                const cv::Mat& from_points, const cv::Mat& to_points) {
  int count = from_points.checkVector(2, CV_32F);
  require(count > 0 && count == to_points.checkVector(2, CV_32F) && from_points.isContinuous() && to_points.isContinuous() &&
              from_points.type() == to_points.type() && from_points.size() == to_points.size(),
          "the points must be CV_32F, and as many in both images");
  require(from.size() == to.size() || to.empty(), "the images must have the same size");
  check_all_finite(to_points);
  cv::Mat points = from_points.reshape(1, count);
  require(cv::checkRange(points.col(0), true, nullptr, 0, from.cols) && cv::checkRange(points.col(1), true, nullptr, 0, from.rows),
          "a point is outside the image");
  auto* ric = dynamic_cast<cv::ximgproc::RICInterpolator*>(&interpolator);
  float half = ric ? 0 : 0.5f;
  std::set<std::pair<int, int>> pixels;
  for (int i = 0; i < points.rows; ++i)
    pixels.insert({std::min(static_cast<int>(points.at<float>(i, 0) + half), from.cols - 1),
                   std::min(static_cast<int>(points.at<float>(i, 1) + half), from.rows - 1)});
  count = static_cast<int>(pixels.size());
  if (ric) {
    require(count >= std::max(ric->getK(), ric->getSuperpixelNNCnt()) && !to.empty() && from.type() == to.type(),
            "there must be as many matches of different pixels as k and superpixel_nn_cnt, which are 32 and 150 unless they are set, "
            "and two images of the same type");
  } else {
    require(count >= (k < 0 ? -k : 128), "there must be as many matches of different pixels as k, which is 128 unless it is set");
  }
}
#endif

#ifdef RBCV_XFEATURES2D
inline void check_brisk(const std::vector<float>& radii, const std::vector<int>& numbers, float d_max, float d_min,
                        const std::vector<int>& order) {
  require(!radii.empty() && radii.size() == numbers.size() && radii.size() <= 16, "there must be 1 to 16 radii, and as many numbers");
  for (float radius : radii) require(radius >= 0 && radius <= 1000, "a radius must be 0 to 1000");
  for (int number : numbers) require(number > 0 && number <= 100, "a number of points must be 1 to 100");
  require(d_max >= 0 && d_max < 1e6 && d_min >= 0 && d_min < 1e6, "d_max or d_min is out of range");
  require(order.empty(), "OpenCV leaves some pairs unset with index_change");
}

inline void check_msd(int patch, int area, int nms, int nms_scale, int knn, float factor, int scales) {
  require(patch > 0 && patch <= 50 && area > 0 && area <= 50 && nms >= 0 && nms <= 1000, "a radius is out of range");
  require(nms_scale == 0, "OpenCV reads outside its memory for other values of nms_scale_radius than 0");
  require(knn > 0 && knn <= (2 * area + 1) * (2 * area + 1) - 1, "the number of neighbors does not fit the search area");
  require(factor > 1 && factor <= 10 && (scales == -1 || (scales > 0 && scales <= 32)),
          "the scale factor must be more than 1, and the number of scales 1 to 32, or -1");
}

inline void check_scales(int octaves, int layers) {
  require(octaves > 0 && octaves <= 8 && layers > 0 && layers <= 16, "there must be 1 to 8 octaves and 1 to 16 layers");
}
#endif

// The detectors of xfeatures2d trust the image and the key points.
#ifdef RBCV_XFEATURES2D
inline void check_keypoints(const cv::Mat& image, const std::vector<cv::KeyPoint>& points) {
  require(image.dims == 2 && image.rows >= 16 && image.cols >= 16, "the image is too small");
  for (auto& p : points)
    require(p.pt.x >= 0 && p.pt.y >= 0 && p.pt.x < image.cols && p.pt.y < image.rows && p.size >= 0 && p.size < 1e4 &&
                std::abs(p.angle) < 1e4 && std::abs(p.octave) < 1 << 24,
            "a key point is outside the image, or its size or angle is out of range");
}
#endif

void check_affine_backend(cv::Feature2D& backend) {
#ifdef RBCV_XFEATURES2D
  using namespace cv::xfeatures2d;
  require(!dynamic_cast<MSDDetector*>(&backend) && !dynamic_cast<TBMR*>(&backend), "this detector cannot look at tilted images");
#endif
}

#ifdef RBCV_SHAPE
// The constructor takes any numbers of bins. With negative ones, OpenCV writes before the memory that it gets.
inline void check_shape_context(const cv::ShapeDistanceExtractor& extractor) {
  auto* context = dynamic_cast<const cv::ShapeContextDistanceExtractor*>(&extractor);
  if (!context) return;
  for (int bins : {context->getAngularBins(), context->getRadialBins()})
    require(bins > 0 && bins <= 1000, "angular_bins and radial_bins must be 1 to 1000");
}
#endif

#ifdef RBCV_XFEATURES2D
// It has tables for 64 radii, 64 directions of the gradients and 360 degrees.
inline void check_daisy(const cv::xfeatures2d::DAISY& daisy, const std::vector<std::vector<cv::KeyPoint>>& points) {
  auto within = [](double value, double smallest, double largest) { return value >= smallest && value <= largest; };
  require(within(daisy.getRadius(), 1e-3, 1e3) && within(daisy.getQRadius(), 1, 63) && within(daisy.getQTheta(), 1, 360) &&
              within(daisy.getQHist(), 1, 63),
          "radius must be up to 1000, q_radius and q_hist 1 to 63, and q_theta 1 to 360");
  cv::Mat h = daisy.getH();
  require(h.empty() || (h.size() == cv::Size(3, 3) && h.channels() == 1 && cv::checkRange(h)), "h must be a 3x3 matrix");
  // With both, OpenCV takes the height of the image for the number of directions, and writes outside of the descriptors.
  require(h.empty() || !daisy.getInterpolation(), "h works only without interpolation; set interpolation = false");
  if (!daisy.getUseOrientation()) return;
  for (auto& list : points)
    for (auto& p : list) require(p.angle >= 0 && p.angle < 360, "with use_orientation, every key point needs an angle from 0 to 360");
}
#endif

void renew_daisy([[maybe_unused]] Ref<cv::Feature2D>& detector) {
#ifdef RBCV_XFEATURES2D
  auto* old = dynamic_cast<cv::xfeatures2d::DAISY*>(&*detector);
  if (!old) return;
  detector.replace(cv::xfeatures2d::DAISY::create(
      old->getRadius(), old->getQRadius(), old->getQTheta(), old->getQHist(),
      static_cast<cv::xfeatures2d::DAISY::NormalizationType>(old->getNorm()), old->getH(), old->getInterpolation(),
      old->getUseOrientation()));
#endif
}

void check_features(cv::Feature2D& detector, const std::vector<cv::Mat>& images, const std::vector<cv::Mat>& masks,
                    const std::vector<std::vector<cv::KeyPoint>>& points, bool tilted) {
#ifdef RBCV_XFEATURES2D
  using namespace cv::xfeatures2d;
  if (!tilted && !is_contrib(detector)) return;
  int smallest = 8;
  if (auto* affine = dynamic_cast<cv::AffineFeature*>(&detector)) {
    // It gives the detector images that are narrower by the tilt.
    std::vector<float> tilts, rolls;
    affine->getViewParams(tilts, rolls);
    for (float tilt : tilts) {
      require(tilt >= 1 && tilt < 1000, "a tilt must be 1 to 1000");
      smallest = std::max(smallest, static_cast<int>(16 * tilt));
    }
  }
  if (auto* kaze = dynamic_cast<KAZE*>(&detector)) {
    check_scales(kaze->getNOctaves(), kaze->getNOctaveLayers());
  } else if (auto* akaze = dynamic_cast<AKAZE*>(&detector)) {
    check_scales(akaze->getNOctaves(), akaze->getNOctaveLayers());
    require(akaze->getDescriptorType() >= AKAZE::DESCRIPTOR_KAZE_UPRIGHT && akaze->getDescriptorType() <= AKAZE::DESCRIPTOR_MLDB,
            "there is no such descriptor_type");
    require(akaze->getDescriptorChannels() >= 1 && akaze->getDescriptorChannels() <= 3 && akaze->getDescriptorSize() >= 0 &&
                akaze->getDescriptorSize() <= 162 * akaze->getDescriptorChannels(),
            "descriptor_channels must be 1 to 3, and descriptor_size at most 162 for each");
  } else if (auto* msd = dynamic_cast<MSDDetector*>(&detector)) {
    check_msd(msd->getPatchRadius(), msd->getSearchAreaRadius(), msd->getNmsRadius(), msd->getNmsScaleRadius(), msd->getKNN(),
              msd->getScaleFactor(), msd->getNScales());
    // The smallest scale must have room for the search area too.
    double scales = msd->getNScales() == -1 ? 1 : msd->getNScales() - 1;
    double size = (2 * (msd->getPatchRadius() + msd->getSearchAreaRadius()) + 2) * std::pow(msd->getScaleFactor(), scales);
    smallest = static_cast<int>(std::min(size, 1e6)) + 1;
  } else if (auto* surf = dynamic_cast<SURF*>(&detector)) {
    check_scales(surf->getNOctaves(), surf->getNOctaveLayers());
  } else if (auto* daisy = dynamic_cast<DAISY*>(&detector)) {
    check_daisy(*daisy, points);
  }
  auto* star = dynamic_cast<StarDetector*>(&detector);
  if (star) require(star->getMaxSize() <= 128, "max_size must be at most 128");
  auto* tbmr = dynamic_cast<TBMR*>(&detector);
  if (tbmr) {
    int scales = tbmr->getNScales();
    require(scales <= 1 || (tbmr->getScaleFactor() >= 1.01 && scales <= 100), "scale_factor must be more than 1, and n_scales at most 100");
    double size = scales <= 1 ? 8 : 8 * std::pow(tbmr->getScaleFactor(), scales - 1);
    smallest = static_cast<int>(std::min(size, 1e6));
  }
  for (size_t i = 0; i < images.size(); ++i) {
    auto& image = images[i];
    if (image.empty()) continue;
    if (star) {
      // It looks for larger values nearby, without a check of the edge. No key point is near the edge, by the largest size.
      static const int sizes[] = {2, 4, 6, 8, 12, 16, 22, 32, 46, 64, 90, 128};
      int i = 0;
      while (i < 11 && sizes[i] < star->getMaxSize() && sizes[i + 1] * 3 / 2 < std::min(image.rows, image.cols)) ++i;
      require(star->getSuppressNonmaxSize() >= 0 && star->getSuppressNonmaxSize() / 2 <= sizes[i] * 3 / 2,
              "suppress_nonmax_size is negative, or too large for max_size and the image");
    }
    // It keeps one value for 4x4 pixels, and writes outside when some pixels are left over.
    require(!tbmr || (image.cols % 4 == 0 && image.rows % 4 == 0), "TBMR needs an image whose width and height are multiples of 4");
    require(image.dims == 2 && image.rows >= smallest && image.cols >= smallest, "the image is too small");
    if (image.depth() >= CV_32F) check_all_finite(image);
    if (i < masks.size()) check_mask(image, masks[i]);
    if (i < points.size()) check_keypoints(image, points[i]);
  }
#endif
}

#ifdef RBCV_XFEATURES2D
inline void check_gms(cv::Size size1, cv::Size size2, const std::vector<cv::KeyPoint>& points1,
                      const std::vector<cv::KeyPoint>& points2, const std::vector<cv::DMatch>& matches) {
  auto inside = [](cv::Size size, const std::vector<cv::KeyPoint>& points) {
    for (auto& p : points)
      require(p.pt.x >= 0 && p.pt.y >= 0 && p.pt.x < size.width && p.pt.y < size.height, "a key point is outside the image");
  };
  inside(size1, points1);
  inside(size2, points2);
  check_matches(std::vector<std::vector<cv::DMatch>>{matches}, {}, points1.size(), points2.size());
}

inline void check_signatures(const cv::xfeatures2d::PCTSignatures& s) {
  auto points = s.getSamplingPoints();
  auto seeds = s.getInitSeedIndexes();
  require(!seeds.empty() && seeds.size() <= points.size(), "there must be a seed, and no more seeds than points");
  for (auto& p : points) require(p.x >= 0 && p.y >= 0 && p.x < 1 && p.y < 1, "the points must be between 0 and 1");
  for (int seed : seeds) require(seed >= 0 && seed < static_cast<int>(points.size()), "a seed is out of range");
  require(s.getGrayscaleBits() > 0 && s.getGrayscaleBits() <= 8 && s.getWindowRadius() >= 0 && s.getWindowRadius() <= 100,
          "grayscale_bits must be 1 to 8, and window_radius 0 to 100");
  require(s.getIterationCount() >= 0 && s.getIterationCount() <= 10000 && s.getMaxClustersCount() > 0 && s.getDropThreshold() >= 0 &&
              s.getDropThreshold() < 1,
          "iteration_count, max_clusters_count or drop_threshold is out of range");
}

#endif

#ifdef RBCV_REG
inline void check_registration(const cv::Mat& a, const cv::Mat& b) {
  require(a.size() == b.size() && a.type() == b.type() && a.dims == 2 && a.rows >= 3 && a.cols >= 3 && (a.channels() == 1 || a.channels() == 3),
          "the images must have the same size and type, 1 or 3 channels, and be at least 3x3");
}
#endif

#ifdef RBCV_PHASE_UNWRAPPING
inline void check_unwrapping(const cv::phase_unwrapping::HistogramPhaseUnwrapping::Params& p) {
  require(p.width > 0 && p.height > 0 && p.width < 1 << 14 && p.height < 1 << 14, "the size is out of range");
  require(p.histThresh > 0 && p.histThresh < 32 * CV_PI * CV_PI && p.nbrOfSmallBins > 0 && p.nbrOfLargeBins > 0 &&
              p.nbrOfSmallBins <= 1 << 16 && p.nbrOfLargeBins <= 1 << 16,
          "the threshold or the number of bins is out of range");
}
#endif

#ifdef RBCV_STRUCTURED_LIGHT
inline void check_pattern_size(int width, int height) {
  require(width > 1 && height > 1 && width < 1 << 14 && height < 1 << 14, "the size of the projector is out of range");
}

inline void check_pattern_images(const std::vector<cv::Mat>& images, size_t count) {
  require(images.size() >= count, "too few images");
  for (auto& image : images)
    require(image.type() == CV_8UC1 && !image.empty() && image.dims == 2 && image.size() == images[0].size(),
            "the images must be CV_8UC1 and have the same size");
}

inline void check_decode(cv::structured_light::StructuredLightPattern& pattern, const std::vector<std::vector<cv::Mat>>& images,
                         const std::vector<cv::Mat>& black, const std::vector<cv::Mat>& white) {
  auto* gray = dynamic_cast<cv::structured_light::GrayCodePattern*>(&pattern);
  require(gray, "only a GrayCodePattern can decode");
  require(images.size() == 2 && black.size() == 2 && white.size() == 2, "there must be 2 cameras");
  check_pattern_images(black, 2);
  check_pattern_images(white, 2);
  for (auto& camera : images) {
    check_pattern_images(camera, gray->getNumberOfPatternImages());
    require(camera[0].size() == black[0].size() && camera[0].size() == white[0].size(), "the images must have the same size");
  }
}

inline void check_sinusoidal(const cv::structured_light::SinusoidalPattern::Params& p) {
  check_pattern_size(p.width, p.height);
  require(p.nbrOfPeriods >= 3 && p.nbrOfPeriods <= (p.horizontal ? p.height : p.width), "the number of periods is out of range");
  require(p.nbrOfPixelsBetweenMarkers > 0, "the number of pixels between markers must be positive");
}
#endif

#ifdef RBCV_XOBJDETECT
inline void check_hog(cv::Size window, cv::Size block, cv::Size stride, cv::Size cell, int bins, int levels) {
  for (auto& size : {window, block, stride, cell})
    require(size.width > 0 && size.height > 0 && size.width <= 1 << 12 && size.height <= 1 << 12, "the sizes must be positive");
  require(block.width % cell.width == 0 && block.height % cell.height == 0, "the block must consist of whole cells");
  require(window.width >= block.width && window.height >= block.height && (window.width - block.width) % stride.width == 0 &&
              (window.height - block.height) % stride.height == 0,
          "the blocks must fill the window");
  require(bins > 0 && bins <= 180 && levels > 0 && levels <= 1000, "the number of bins or levels is out of range");
}

inline void check_hog_call(const cv::HOGDescriptor& hog, const cv::Mat& image, cv::Size stride, cv::Size padding) {
  check_hog(hog.winSize, hog.blockSize, hog.blockStride, hog.cellSize, hog.nbins, hog.nlevels);
  require(image.depth() == CV_8U && !image.empty(), "the image must have 8-bit numbers");
  require(stride == cv::Size() || (stride.width > 0 && stride.height > 0), "win_stride must be positive");
  require(padding.width <= 1 << 12 && padding.height <= 1 << 12, "the padding is too large");
  require(image.cols + 2 * std::max(padding.width, 0) >= hog.winSize.width &&
              image.rows + 2 * std::max(padding.height, 0) >= hog.winSize.height,
          "the image is smaller than the window");
}
#endif

}  // namespace rbcv

#include "checks_models.hpp"
