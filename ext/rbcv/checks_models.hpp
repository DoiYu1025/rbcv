// Checks models before OpenCV reads them. OpenCV uses many numbers in these files as positions in memory without a check,
// so that a file made for it could change the memory of the process. Only checks_contrib.hpp includes this.
#pragma once
#include "generated.hpp"

namespace rbcv {

inline void check_model(bool ok) { check(ok, "the model is damaged"); }

template <typename T>
std::vector<T> model_numbers(const cv::FileNode& node) {
  std::vector<T> result;
  if (node.isMap()) {
    cv::Mat m;
    node >> m;
    check_model(m.type() == cv::traits::Type<T>::value);
    if (!m.empty()) m.reshape(0, 1).copyTo(result);
  } else if (node.isSeq()) {
    node >> result;
  }
  return result;
}

inline cv::Mat model_mat(const cv::FileNode& node, int type) {
  cv::Mat m;
  node >> m;
  check_model(!m.empty() && m.dims <= 2 && m.type() == type && m.isContinuous());
  return m;
}

template <typename T>
bool all_within(const std::vector<T>& numbers, int first, int end) {
  return std::all_of(numbers.begin(), numbers.end(), [&](int n) { return n >= first && n < end; });
}

#ifdef RBCV_ML
// Follows DTreesImpl::readParams, readSplit and readTree.
class TreeChecker {
 public:
  explicit TreeChecker(const cv::FileNode& model) {
    bool classifier = static_cast<int>(model["is_classifier"]) != 0;
    int all = model["var_all"], count = model["var_count"];
    check_model(all > 0 && all <= 1 << 24);
    index_ = model_numbers<int>(model["var_idx"]);
    model["var_type"] >> types_;
    categories_ = model_numbers<int>(model["cat_map"]);

    bool old;
    if (!model["format"].empty()) old = static_cast<int>(model["format"]) < 3;
    else if (!model["cat_ofs"].empty() || !model["missing_subst"].empty() || !model["class_labels"].empty()) old = false;
    else old = static_cast<int>(types_.size()) != all || count + 1 != all;
    if (old && types_.size() <= static_cast<size_t>(all)) extend_types(all, classifier);
    int size = static_cast<int>(types_.size());
    check_model(size > 1 && all_within(types_, 0, 2) && all_within(index_, 0, size));

    std::vector<int> labels;
    if (old) {
      labels = old_offsets(model_numbers<int>(model["cat_count"]));
    } else {
      std::vector<float> substitutes;
      model["cat_ofs"] >> offsets_;
      model["missing_subst"] >> substitutes;
      model["class_labels"] >> labels;
      check_model(substitutes.empty() || substitutes.size() >= types_.size());
    }
    classes_ = static_cast<int>(labels.size());
    global_ = index_.empty() || static_cast<int>(model["global_var_idx"]) != 0;

    cv::FileNode trees = model["trees"], settings = model["training_params"];
    cv::FileNode boost = model["boosting_type"].empty() ? settings["boosting_type"] : model["boosting_type"];
    if (!boost.empty()) {
      check_model(classes_ == 2);
      classifier = boost.isString() && boost.string() == "DiscreteAdaboost";
    }
    classifier_ = classifier;
    check_model(!classifier || classes_ > 0);
    if (trees.empty()) check_tree(model["nodes"]);
    for (const auto& tree : trees) check_tree(tree["nodes"]);
  }

 private:
  void extend_types(int all, bool classifier) {
    std::vector<uchar> types(all + 1, 0);
    check_model(index_.empty() || (index_.size() <= types_.size() && all_within(index_, 0, all)));
    size_t given = index_.empty() ? types_.size() : index_.size();
    for (size_t i = 0; i < given; ++i) types[index_.empty() ? i : index_[i]] = types_[i];
    types[all] = classifier;
    types_ = types;
  }

  // Returns the labels, which old files keep after the categories.
  std::vector<int> old_offsets(const std::vector<int>& counts) {
    size_t end = 0, next = 0;
    for (size_t i = 0; i + 1 < types_.size(); ++i) {
      size_t start = types_[i] ? end : 0;
      if (types_[i]) {
        check_model(next < counts.size() && counts[next] >= 0);
        end += counts[next++];
        check_model(end <= categories_.size());
      }
      offsets_.emplace_back(static_cast<int>(start), types_[i] ? static_cast<int>(end) : 0);
    }
    std::vector<int> labels(categories_.begin() + end, categories_.end());
    categories_.resize(end);
    return labels;
  }

  void check_tree(const cv::FileNode& nodes) const {
    check_model(nodes.isSeq());
    size_t open = 1;  // places for nodes: each split makes two and takes one
    for (const auto& node : nodes) {
      check_model(open > 0 && node.isMap());
      if (classifier_) {
        int label = node["norm_class_idx"];
        check_model(label >= 0 && label < classes_);
      }
      cv::FileNode splits = node["splits"];
      if (splits.empty()) {
        --open;
        continue;
      }
      ++open;
      check_model(splits.isSeq());
      for (const auto& split : splits) check_split(split);
    }
    check_model(open == 0);
  }

  void check_split(const cv::FileNode& split) const {
    int variable = split["var"], inputs = static_cast<int>(types_.size()) - 1;
    check_model(split.isMap() && variable >= 0);
    if (!global_) {
      check_model(variable < static_cast<int>(index_.size()));
      variable = index_[variable];
    } else if (!index_.empty()) {
      check_model(std::find(index_.begin(), index_.end(), variable) != index_.end());
    }
    check_model(variable < inputs);  // the last one is the response
    if (!types_[variable]) return;
    check_model(variable < static_cast<int>(offsets_.size()));
    cv::Vec2i range = offsets_[variable];
    check_model(range[0] >= 0 && range[0] < range[1] && range[1] <= static_cast<int>(categories_.size()));
    cv::FileNode chosen = split["in"].empty() ? split["not_in"] : split["in"];
    auto check_category = [&](const cv::FileNode& node) {
      int category = node;
      check_model(node.isInt() && category >= 0 && category < range[1] - range[0]);
    };
    if (chosen.isInt()) check_category(chosen);
    else for (const auto& node : chosen) check_category(node);
  }

  std::vector<int> index_, categories_;
  std::vector<uchar> types_;
  std::vector<cv::Vec2i> offsets_;
  int classes_ = 0;
  bool classifier_ = false, global_ = false;
};

inline void check_svm_file(const cv::FileNode& model) {
  int vectors = model["sv_total"], variables = model["var_count"], classes = model["class_count"];
  check_model(vectors > 0 && variables > 0 && variables <= 1 << 24 && classes >= 0 && classes < 1 << 15);
  cv::FileNode type = model["svm_type"].empty() ? model["svmType"] : model["svm_type"];
  bool classifier = type.isString() && (type.string() == "C_SVC" || type.string() == "NU_SVC");
  check_model(!classifier || classes > 1);
  if (!model["class_labels"].empty())
    check_model(model_mat(model["class_labels"], CV_32SC1).total() == static_cast<size_t>(classes));
  else check_model(classes < 2);
  auto check_vectors = [&](const cv::FileNode& list, int count) {
    check_model(list.isSeq() && list.size() == static_cast<size_t>(count));
    for (const auto& vector : list) check_model(vector.isSeq() && vector.size() == static_cast<size_t>(variables));
  };
  check_vectors(model["support_vectors"], vectors);
  if (int count = model["uncompressed_sv_total"]; count > 0) check_vectors(model["uncompressed_support_vectors"], count);
  cv::FileNode functions = model["decision_functions"];
  check_model(functions.isSeq() && functions.size() == static_cast<size_t>(classes > 1 ? classes * (classes - 1) / 2 : 1));
  for (const auto& function : functions) {
    int count = function["sv_count"];
    std::vector<int> index = model_numbers<int>(function["index"]);
    check_model(count > 0 && function["alpha"].size() == static_cast<size_t>(count) && all_within(index, 0, vectors));
    check_model(classes < 2 ? count <= vectors : index.size() == static_cast<size_t>(count));
  }
}

inline void check_network_file(const cv::FileNode& model) {
  std::vector<int> layers = model_numbers<int>(model["layer_sizes"]);
  check_model(layers.size() >= 2 && all_within(layers, 1, 1 << 24));
  auto check_size = [](const cv::FileNode& numbers, double size) { check_model(numbers.isSeq() && numbers.size() == size); };
  check_size(model["input_scale"], 2.0 * layers.front());
  check_size(model["output_scale"], 2.0 * layers.back());
  check_size(model["inv_output_scale"], 2.0 * layers.back());
  cv::FileNode weights = model["weights"];
  check_size(weights, static_cast<double>(layers.size()) - 1);
  size_t i = 1;
  for (const auto& numbers : weights) {
    check_size(numbers, (layers[i - 1] + 1.0) * layers[i]);
    ++i;
  }
}

inline void check_bayes_file(const cv::FileNode& model) {
  int all = model["var_all"], classes = static_cast<int>(model_mat(model["cls_labels"], CV_32SC1).total());
  cv::Mat index;
  model["var_idx"] >> index;
  check_model(all > 0 && (index.empty() || (index.type() == CV_32SC1 && index.isContinuous())));
  if (!index.empty()) check_model(cv::checkRange(index, true, nullptr, 0, all));
  int count = index.empty() ? all : static_cast<int>(index.total());
  check_model(model_mat(model["c"], CV_64FC1).total() == static_cast<size_t>(classes));
  for (const char* name : {"count", "sum", "productsum", "avg", "inv_eigen_values", "cov_rotate_mats"})
    check_model(model[name].isSeq() && model[name].size() == static_cast<size_t>(classes));
  for (const auto& node : model["avg"]) check_model(model_mat(node, CV_64FC1).size() == cv::Size(count, 1));
  for (const auto& node : model["inv_eigen_values"]) check_model(model_mat(node, CV_64FC1).total() == static_cast<size_t>(count));
  for (const auto& node : model["cov_rotate_mats"]) check_model(model_mat(node, CV_64FC1).size() == cv::Size(count, count));
}

inline void check_em_file(const cv::FileNode& model) {
  cv::FileNode settings = model["training_params"];
  int clusters = settings["nclusters"];
  cv::Mat means = model_mat(model["means"], CV_64FC1);
  check_model(clusters > 0 && means.rows == clusters && model["covs"].size() == static_cast<size_t>(clusters));
  check_model(model_mat(model["weights"], CV_64FC1).total() == static_cast<size_t>(clusters));
  for (const auto& node : model["covs"]) check_model(model_mat(node, CV_64FC1).size() == cv::Size(means.cols, means.cols));
}

inline void check_neighbors_file(const cv::FileNode& model) {
  cv::Mat samples = model_mat(model["samples"], CV_32FC1), responses = model_mat(model["responses"], CV_32FC1);
  check_model(responses.rows == samples.rows);
}

inline void check_regression_file(const cv::FileNode& model) {
  cv::Mat old = model_mat(model["o_labels"], CV_32SC1), now = model_mat(model["n_labels"], CV_32SC1);
  check_model(old.size() == now.size());
}

inline void check_tree_flags(const cv::ml::DTrees& trees, int flags) {
  require(!(flags & cv::ml::DTrees::PREPROCESSED_INPUT), "PREPROCESSED_INPUT is only for OpenCV itself");
  require((flags & cv::ml::DTrees::PREDICT_MASK) != cv::ml::DTrees::PREDICT_MAX_VOTE || trees.isClassifier(),
          "only a classifier can vote");
}
#endif

#ifdef RBCV_FACE
inline void check_face_file(const cv::face::FaceRecognizer& recognizer, const cv::FileNode& model) {
  bool lbph = dynamic_cast<const cv::face::LBPHFaceRecognizer*>(&recognizer) != nullptr;
  cv::FileNode faces = model[lbph ? "histograms" : "projections"];
  if (faces.empty()) return;  // not trained
  check_model(model_mat(model["labels"], CV_32SC1).total() == faces.size());
  if (!lbph) return;
  // OpenCV compares as many numbers as the settings ask for.
  int neighbors = model["neighbors"], x = model["grid_x"], y = model["grid_y"];
  check_lbph(model["radius"], neighbors, x, y);
  double size = std::exp2(neighbors) * x * y;
  for (const auto& node : faces) check_model(static_cast<double>(model_mat(node, CV_32FC1).total()) == size);
}

// OpenCV counts the model as loaded even if there is no such file, or something else in it, and crashes when it is used.
inline void check_facemark_file(const cv::face::Facemark& facemark, const std::string& path) {
  std::vector<std::string> names;
  if (dynamic_cast<const cv::face::FacemarkAAM*>(&facemark)) {
    names = {"AAM_tri", "scales", "s0", "S", "Q", "scale0_resolution", "scale0_textureIdx", "scale0_base_shape", "scale0_A",
             "scale0_A0", "scale0_AA", "scale0_AA0", "scale0_ind1", "scale0_ind2"};
  } else if (dynamic_cast<const cv::face::FacemarkLBF*>(&facemark)) {
    names = {"stages_n", "tree_n", "tree_depth", "n_landmarks", "regressor_meanshape", "weights_0"};
  } else {
    return;
  }
  cv::FileStorage file(path, cv::FileStorage::READ);
  check(file.isOpened(), "cannot read the model", path);
  for (auto& name : names) check(!file[name].empty(), "this is not a model of this class", path);
}
#endif

// Does nothing for other classes and for files that OpenCV rejects itself.
inline void check_model_node(const cv::Algorithm& object, const cv::FileNode& model) {
  if (model.empty()) return;
  check_matrices(model);
#ifdef RBCV_ML
  if (dynamic_cast<const cv::ml::DTrees*>(&object)) TreeChecker{model};
  if (dynamic_cast<const cv::ml::SVM*>(&object)) check_svm_file(model);
  if (dynamic_cast<const cv::ml::ANN_MLP*>(&object)) check_network_file(model);
  if (dynamic_cast<const cv::ml::NormalBayesClassifier*>(&object)) check_bayes_file(model);
  if (dynamic_cast<const cv::ml::EM*>(&object)) check_em_file(model);
  if (dynamic_cast<const cv::ml::KNearest*>(&object)) check_neighbors_file(model);
  if (dynamic_cast<const cv::ml::LogisticRegression*>(&object)) check_regression_file(model);
#endif
#ifdef RBCV_FACE
  if (auto* face = dynamic_cast<const cv::face::FaceRecognizer*>(&object)) check_face_file(*face, model);
#endif
}

void check_contrib_model(const cv::Algorithm& object, const cv::FileNode& model) { check_model_node(object, model); }

inline void check_model_file(const cv::Algorithm& object, const std::string& path, const std::string& name = "") {
  check_file(path, [&](const cv::FileStorage& file) {
    check_model_node(object, name.empty() ? file.getFirstTopLevelNode() : file[name]);
  });
}

#ifdef RBCV_TEXT
inline void check_text_model(const std::string& path) { check_model_file(*cv::ml::Boost::create(), path); }
#endif

#ifdef RBCV_QUALITY
inline void check_brisque_files(const std::string& model, const std::string& range) {
  check_model_file(*cv::ml::SVM::create(), model);
  check_file(range, [](const cv::FileStorage& file) {
    check_matrices(file.root());
    check_model(model_mat(file["range"], CV_32FC1).size() == cv::Size(36, 2));
  });
}
#endif

#ifdef RBCV_XOBJDETECT
// OpenCV only checks x + width, which a negative width passes.
inline void check_cascade_rect(const cv::FileNode& rect, size_t size) {
  check_model(rect.isSeq() && rect.size() == size);
  for (int i = 0; i < 4; ++i) check_model(static_cast<int>(rect[i]) >= 0 && static_cast<int>(rect[i]) <= 1000000);
}

// OpenCV follows the numbers of the nodes, of the leaves and of the features without a check.
inline void check_cascade(const cv::FileNode& model) {
  if (model["stages"].empty() || model["featureType"].empty()) {
    // The format of OpenCV 1. OpenCV writes the rectangles into a list of 3, and numbers the leaves itself.
    for (const auto& stage : model["stages"])
      for (const auto& tree : stage["trees"]) {
        int size = static_cast<int>(tree.size()), leaves = 0, i = 0;
        for (const auto& node : tree) {
          cv::FileNode rects = node["feature"]["rects"];
          check_model(rects.isSeq() && rects.size() <= 3);
          for (const auto& rect : rects) check_cascade_rect(rect, 5);
          for (const char* side : {"left", "right"}) {
            int next = node[std::string(side) + "_node"];
            if (!node[std::string(side) + "_val"].empty()) ++leaves;
            else check_model(next > i && next < size);
          }
          ++i;
        }
        check_model(size > 0 && leaves == size + 1);
      }
    return;
  }
  std::string kind = model["featureType"].isString() ? model["featureType"].string() : "";
  if (kind != "HAAR" && kind != "LBP") return;  // OpenCV raises
  bool haar = kind == "HAAR";
  int categories = model["featureParams"]["maxCatCount"], features = static_cast<int>(model["features"].size());
  check_model(categories == (haar ? 0 : 256));
  for (const auto& feature : model["features"]) {
    if (!haar) {
      check_cascade_rect(feature["rect"], 4);
      continue;
    }
    check_model(feature["rects"].isSeq() && feature["rects"].size() <= 3);
    for (const auto& rect : feature["rects"]) check_cascade_rect(rect, 5);
  }
  size_t step = 3 + (categories ? categories / 32 : 1);
  for (const auto& stage : model["stages"])
    for (const auto& tree : stage["weakClassifiers"]) {
      cv::FileNode nodes = tree["internalNodes"];
      int size = static_cast<int>(nodes.size() / step);
      check_model(nodes.isSeq() && size > 0 && nodes.size() % step == 0 && tree["leafValues"].size() == size_t(size) + 1);
      auto numbers = nodes.begin();
      for (int i = 0; i < size; ++i) {
        for (int side = 0; side < 2; ++side, ++numbers) {
          int next = *numbers;
          check_model(next > 0 ? next > i && next < size : next >= -size);
        }
        int feature = *numbers;
        check_model(feature >= 0 && feature < features);
        for (size_t k = 2; k < step; ++k) ++numbers;
      }
    }
}

inline void check_cascade_file(const std::string& path) {
  check_file(path, [](const cv::FileStorage& file) { check_cascade(file.getFirstTopLevelNode()); });
}
#endif

}  // namespace rbcv
