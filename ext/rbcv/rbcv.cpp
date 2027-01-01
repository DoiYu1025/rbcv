#include "generated.hpp"
#include <opencv2/highgui.hpp>
#include <climits>
#include <cmath>
#include <cstring>
#include <map>

using namespace Rice;

namespace rbcv {

Class rb_eError, rb_cMat, rb_cContour, rb_cRotatedRect, rb_cKeyPoint, rb_cDMatch;
Class rb_cPoint, rb_cPoint3, rb_cSize, rb_cRect, rb_cTermCriteria, rb_cDetectedFace;
Class rb_cLineSegment, rb_cConnectedComponent;
Module rb_mRbCV;

VALUE dispatch(int argc, const VALUE* argv, VALUE self, const Function* overloads, size_t count) {
  return detail::cpp_protect([&]() -> VALUE {
    std::exception_ptr first_error;
    for (size_t i = 0; i < count; ++i) {
      Args args(argc, argv, self);
      try {
        return overloads[i](args);
      } catch (const Exception&) {
        if (args.matched()) throw;
        if (!first_error) first_error = std::current_exception();
      } catch (const std::exception&) {
        if (args.matched()) throw;
        if (!first_error) first_error = std::current_exception();
      }
    }
    std::rethrow_exception(first_error);
  });
}

long long Symbols::operator[](const std::string& name) const {
  for (auto& [known, value] : values)
    if (name == known) return value;
  // As Ruby does for a misspelled method.
  std::vector<std::string> similar;
  VALUE did_you_mean = rb_intern("DidYouMean");
  if (values.size() > 12 && rb_const_defined(rb_cObject, did_you_mean)) {
    Array names;
    for (auto& [known, value] : values) names.push(String(known));
    Object checker = Object(protect(rb_const_get, rb_cObject, did_you_mean)).const_get("SpellChecker");
    Hash options;
    options[Symbol("dictionary")] = names;
    VALUE arguments = options.value();
    Object instance(protect(rb_funcallv_kw, checker.value(), rb_intern("new"), 1, &arguments, RB_PASS_KEYWORDS));
    for (auto found : Array(instance.call("correct", String(name)))) similar.push_back(String(Object(found).value()).str());
  } else if (values.size() <= 12) {
    for (auto& [known, value] : values) similar.push_back(known);
  }
  std::string message = "unknown symbol :" + name;
  for (size_t i = 0; i < similar.size(); ++i) message += (i ? ", :" : values.size() > 12 ? "; did you mean :" : "; use :") + similar[i];
  throw std::invalid_argument(message);
}

void get_settings(VALUE hash, std::vector<int>& out, const Symbols& symbols) {
  Items pairs(protect(rb_funcall, hash, rb_intern("to_a"), 0));
  for (long i = 0; i < pairs.size(); ++i) {
    Items pair(pairs[i]);
    VALUE key = pair[0], value = pair[1];
    if (!RB_SYMBOL_P(key)) throw std::invalid_argument("expected a Hash with symbols as keys");
    std::string name = symbol_name(key);
    out.push_back(static_cast<int>(symbols[name]));
    int n;
    if (value == Qtrue || value == Qfalse) n = value == Qtrue;
    else if (RB_SYMBOL_P(value)) n = static_cast<int>(symbols[name + "_" + symbol_name(value)]);
    else get(value, n);
    out.push_back(n);
  }
}

const Symbols criteria_types{true, {{"count", cv::TermCriteria::COUNT}, {"max_iter", cv::TermCriteria::MAX_ITER},
                                    {"eps", cv::TermCriteria::EPS}}};

void define_result(VALUE& klass, VALUE owner, const char* name, std::initializer_list<const char*> members) {
  std::vector<VALUE> names;
  for (const char* member : members) names.push_back(ID2SYM(rb_intern(member)));
  klass = protect(rb_funcallv, rb_const_get(rb_cObject, rb_intern("Data")), rb_intern("define"),
                  static_cast<int>(names.size()), names.data());
  protect(rb_gc_register_mark_object, klass);
  protect(rb_define_const, owner, name, klass);
}

// OpenCV has to make the values itself. FLANN compares their types with typeid, and on macOS an enum in this library is
// not the same type as in OpenCV's.
void set_flann_param(cv::flann::IndexParams& params, const std::string& name, VALUE value) {
  static const std::map<std::string, std::pair<int, int>> integers = {
    {"trees", {1, 256}}, {"branching", {2, 1024}}, {"iterations", {-1, 100000}}, {"leaf_size", {1, INT_MAX}},
    {"leaf_max_size", {1, INT_MAX}}, {"dim", {-1, INT_MAX}}, {"table_number", {1, 256}}, {"key_size", {1, 30}},
    {"multi_probe_level", {0, 4}}, {"checks", {-2, INT_MAX}}};
  static const std::map<std::string, double> floats = {  // the largest value
    {"eps", 1e10}, {"cb_index", 1e10}, {"target_precision", 1}, {"build_weight", 1e10}, {"memory_weight", 1e10},
    {"sample_fraction", 1}};
  if (auto found = integers.find(name); found != integers.end()) {
    int n;
    get(value, n);
    if (n < found->second.first || n > found->second.second)
      throw std::invalid_argument(name + " must be between " + std::to_string(found->second.first) + " and " +
                                  std::to_string(found->second.second));
    params.setInt(name, n);
  } else if (auto found = floats.find(name); found != floats.end()) {
    float n;
    get(value, n);
    if (!(n >= 0 && n <= found->second)) throw std::invalid_argument(name + " is out of range");
    params.setFloat(name, n);
  } else if (name == "algorithm") {
    cvflann::flann_algorithm_t algorithm;
    get(value, algorithm, Symbols{false, {
      {"linear", cvflann::FLANN_INDEX_LINEAR}, {"kdtree", cvflann::FLANN_INDEX_KDTREE}, {"kmeans", cvflann::FLANN_INDEX_KMEANS},
      {"composite", cvflann::FLANN_INDEX_COMPOSITE}, {"kdtree_single", cvflann::FLANN_INDEX_KDTREE_SINGLE},
      {"hierarchical", cvflann::FLANN_INDEX_HIERARCHICAL}, {"lsh", cvflann::FLANN_INDEX_LSH},
      {"saved", cvflann::FLANN_INDEX_SAVED}, {"autotuned", cvflann::FLANN_INDEX_AUTOTUNED}}});
    params.setAlgorithm(algorithm);
  } else if (name == "centers_init") {
    cvflann::flann_centers_init_t centers;
    get(value, centers, Symbols{false, {
      {"random", cvflann::FLANN_CENTERS_RANDOM}, {"gonzales", cvflann::FLANN_CENTERS_GONZALES},
      {"kmeanspp", cvflann::FLANN_CENTERS_KMEANSPP}, {"groupwise", cvflann::FLANN_CENTERS_GROUPWISE}}});
    cv::flann::KMeansIndexParams source(32, 11, centers);
    (*static_cast<cvflann::IndexParams*>(params.params))[name] = (*static_cast<cvflann::IndexParams*>(source.params))[name];
  } else if (name == "sorted" || name == "explore_all_trees" || name == "reorder") {
    bool on;
    get(value, on);
    params.setBool(name, on);
  } else if (name == "filename") {
    std::string path;
    get_path(value, path);
    params.setString(name, path);
  } else {
    throw std::invalid_argument("FLANN has no setting named " + name);
  }
}

namespace {

// Returns the byte size, rejecting anything OpenCV would not check itself.
size_t checked_bytes(int rows, int cols, int type) {
  if (rows < 0 || cols < 0) throw std::invalid_argument("rows and cols must not be negative");
  if (type < 0 || CV_MAT_TYPE(type) != type || CV_MAT_DEPTH(type) > CV_32U) throw std::invalid_argument("invalid Mat type");
  size_t pixels = static_cast<size_t>(rows) * static_cast<size_t>(cols);
  size_t elem = CV_ELEM_SIZE(type);
  if (pixels > static_cast<size_t>(PTRDIFF_MAX) / elem) throw std::invalid_argument("Mat is too large");
  return pixels * elem;
}

const cv::Mat& self_mat(const Args& args) { return to_mat(args.self()).m; }

bool is_real(int depth) { return depth == CV_16F || depth == CV_16BF || depth == CV_32F || depth == CV_64F; }

// The numbers of a point, or an Array.
Items numbers_of(VALUE v) { return Items(array_of(array_of(v, rb_cPoint), rb_cPoint3)); }
void read_number(VALUE v, double& out) { get(v, out); }
void read_number(VALUE v, int64_t& out) { out = RB_FIXNUM_P(v) ? RB_FIX2LONG(v) : convert<int64_t>(v); }

// A Mat of one element with a color: one number for all channels, or one for each. Numbers outside of the range
// of the type become its smallest or largest value.
cv::Mat color_element(VALUE color, int type) {
  int cn = CV_MAT_CN(type), depth = CV_MAT_DEPTH(type);
  bool whole = depth == CV_64S || depth == CV_64U, real = is_real(depth);
  cv::Mat wide(1, 1, CV_MAKETYPE(whole ? CV_64S : CV_64F, cn)), element;
  auto read = [&](VALUE number, int i) {
    if (whole) return read_number(number, wide.ptr<int64_t>()[i]);
    double& out = wide.ptr<double>()[i];
    read_number(number, out);
    if (std::isnan(out) && !real) throw std::invalid_argument("the color must not be NaN");
    if (!real) out = std::clamp(out, static_cast<double>(INT_MIN), static_cast<double>(depth == CV_32U ? UINT_MAX : INT_MAX));
  };
  if (RTEST(rb_obj_is_kind_of(color, rb_cNumeric))) {
    for (int i = 0; i < cn; ++i) read(color, i);
  } else {
    Items numbers = numbers_of(color);
    if (numbers.size() != cn)
      throw std::invalid_argument("expected one number, or " + std::to_string(cn) + " numbers for the channels");
    for (int i = 0; i < cn; ++i) read(numbers[i], i);
  }
  wide.convertTo(element, depth);
  return element;
}

// Mat::setTo() takes up to 4 channels.
void fill(cv::Mat& m, const cv::Mat& element) {
  if (m.empty()) return;
  size_t size = m.elemSize();
  const cv::Mat* mats[] = {&m, nullptr};
  uchar* data;
  cv::NAryMatIterator plane(mats, &data, 1);
  for (size_t p = 0; p < plane.nplanes; ++p, ++plane) {
    size_t bytes = plane.size * size, done = size;
    std::memcpy(data, element.data, size);
    for (; done < bytes; done += std::min(done, bytes - done)) std::memcpy(data + done, data, std::min(done, bytes - done));
  }
}

// Mat and Contour: new and dup make an object of the receiver's class, which can be a subclass.
template <typename T>
VALUE allocate_data(VALUE klass) {
  return detail::cpp_protect([&]() -> VALUE { return Data_Object<T>(T(), Class(klass)).value(); });
}

VALUE set_mat(VALUE self, cv::Mat&& m) {
  Mat& mat = writable(self);
  if (!mat.m.empty()) throw Rice::Exception(rb_eTypeError, "already initialized");
  mat.replace(std::move(m));
  return self;
}

VALUE mat_initialize(Args& args) {
  int rows, cols, type = CV_8UC1;
  args.required("rows", rows);
  args.required("cols", cols);
  Object color;
  args.optional("type", type, symbols_mat_types);
  args.optional("color", color);
  args.done();
  size_t bytes = checked_bytes(rows, cols, type);
  cv::Mat element;
  if (!NIL_P(color.value())) element = color_element(color.value(), type);
  cv::Mat m(rows, cols, type);
  if (!element.empty()) fill(m, element);
  else if (bytes) std::memset(m.data, 0, bytes);
  return set_mat(args.self(), std::move(m));
}

VALUE mat_from_binary(Args& args) {
  Object data;
  int rows, cols, type = CV_8UC1;
  args.required("data", data);
  args.required("rows", rows);
  args.required("cols", cols);
  args.optional("type", type, symbols_mat_types);
  args.done();
  size_t bytes = checked_bytes(rows, cols, type);
  VALUE s = String(data).value();
  size_t given = RSTRING_LEN(s);
  if (given != bytes)
    throw std::invalid_argument("expected " + std::to_string(bytes) + " bytes, got " + std::to_string(given));
  cv::Mat m(rows, cols, type);
  if (bytes) std::memcpy(m.data, RSTRING_PTR(s), bytes);
  RB_GC_GUARD(s);
  return put(std::move(m));
}

VALUE mat_to_binary(Args& args) {
  args.done();
  const cv::Mat& self = self_mat(args);
  cv::Mat m = self.isContinuous() ? self : self.clone();
  return protect(rb_str_new, reinterpret_cast<const char*>(m.data), static_cast<long>(m.total() * m.elemSize()));
}

// Copies the pixels, so the result does not share memory with self.
VALUE crop(const cv::Mat& m, int x, int y, int width, int height) {
  // OpenCV's own check overflows on huge sizes, so compare by subtracting.
  if (x < 0 || y < 0 || width <= 0 || height <= 0 || width > m.cols - x || height > m.rows - y)
    throw std::invalid_argument("crop area is outside the image");
  return put(m(cv::Rect(x, y, width, height)).clone());
}
VALUE mat_crop(Args& args) {
  int x, y, width, height;
  args.required("x", x);
  args.required("y", y);
  args.required("width", width);
  args.required("height", height);
  args.done();
  return crop(self_mat(args), x, y, width, height);
}
VALUE mat_crop_rect(Args& args) {
  cv::Rect rect;
  args.required("rect", rect);
  args.done();
  return crop(self_mat(args), rect.x, rect.y, rect.width, rect.height);
}

VALUE mat_convert_to(Args& args) {
  int rtype;
  double alpha = 1, beta = 0;
  args.required("rtype", rtype, symbols_mat_types);
  args.optional("alpha", alpha);
  args.optional("beta", beta);
  args.done();
  const cv::Mat& m = self_mat(args);
  cv::Mat dst;
  without_gvl([&] { m.convertTo(dst, rtype, alpha, beta); });
  return put(std::move(dst));
}

VALUE mat_initialize_copy(Args& args) {
  Object other;
  args.required("other", other);
  args.done();
  return set_mat(args.self(), to_mat(other).m.clone());
}

// Compares the bytes: a NaN equals itself, and 0.0 does not equal -0.0.
VALUE mat_equal(Args& args) {
  Object other;
  args.required("other", other);
  args.done();
  if (!Data_Type<Mat>::is_descendant(other)) return Qfalse;
  const cv::Mat &a = self_mat(args), &b = to_mat(other).m;
  if (a.type() != b.type() || a.size != b.size) return Qfalse;
  if (a.empty()) return Qtrue;
  const cv::Mat* mats[] = {&a, &b, nullptr};
  uchar* data[2];
  cv::NAryMatIterator rows(mats, data);
  for (size_t i = 0; i < rows.nplanes; ++i, ++rows)
    if (std::memcmp(data[0], data[1], rows.size * a.elemSize()) != 0) return Qfalse;
  return Qtrue;
}

VALUE mat_inspect(Args& args) {
  args.done();
  const cv::Mat& m = self_mat(args);
  std::string text = std::string("#<") + rb_obj_classname(args.self()) + " ";
  for (int i = 0; i < m.dims; ++i) text += (i ? "x" : "") + std::to_string(m.size[i]);
  return put(text + (m.dims ? " " : "") + cv::typeToString(m.type()) + ">");
}

template <int (*read)(const cv::Mat&)>
VALUE mat_number(Args& args) {
  args.done();
  return put(read(self_mat(args)));
}
int rows(const cv::Mat& m) { return m.rows; }
int cols(const cv::Mat& m) { return m.cols; }
int channels(const cv::Mat& m) { return m.channels(); }
int type(const cv::Mat& m) { return m.type(); }

VALUE mat_empty(Args& args) {
  args.done();
  return put(self_mat(args).empty());
}

// ---- Pixels: mat[x, y] => one number per channel ----

template <typename T>
VALUE numbers(const cv::Mat& pixel) {
  List result;
  for (int i = 0; i < pixel.channels(); ++i) result.push(put(pixel.ptr<T>()[i]));
  return result.value();
}

cv::Mat pixel_at(const cv::Mat& m, int x, int y) {
  if (x < 0 || y < 0 || x >= m.cols || y >= m.rows) throw std::out_of_range("pixel is outside the image");
  return m(cv::Rect(x, y, 1, 1));
}

VALUE mat_at(Args& args) {
  int x, y;
  args.required("x", x);
  args.required("y", y);
  args.done();
  const cv::Mat& m = self_mat(args);
  cv::Mat pixel = pixel_at(m, x, y), wide;
  switch (m.depth()) {
    case CV_64S: return numbers<int64_t>(pixel);
    case CV_64U: return numbers<uint64_t>(pixel);
    case CV_16F: case CV_16BF: case CV_32F: case CV_64F:
      pixel.convertTo(wide, CV_64F);
      return numbers<double>(wide);
    default:
      pixel.convertTo(wide, CV_64S);
      return numbers<int64_t>(wide);
  }
}

VALUE mat_set_at(Args& args) {
  int x, y;
  Object color;
  args.required("x", x);
  args.required("y", y);
  args.required("color", color);
  args.done();
  cv::Mat& m = writable(args.self()).m;
  cv::Mat pixel = pixel_at(m, x, y);
  fill(pixel, color_element(color.value(), m.type()));
  return color.value();
}

VALUE mat_fill(Args& args) {
  Object color;
  cv::Mat mask;
  args.required("color", color);
  args.optional("mask", mask);
  args.done();
  cv::Mat& m = writable(args.self()).m;
  cv::Mat element = color_element(color.value(), m.type());
  if (mask.empty()) {
    fill(m, element);
  } else {
    if (mask.type() != CV_8UC1 || mask.size != m.size)
      throw std::invalid_argument("the mask must have the type CV_8UC1 and the size of the image");
    cv::Mat filled(m.size, m.type());
    fill(filled, element);
    filled.copyTo(m, mask.data == m.data ? mask.clone() : mask);
  }
  return args.self();
}

VALUE mat_size(Args& args) {
  args.done();
  const cv::Mat& m = self_mat(args);
  return put(cv::Size(m.cols, m.rows));
}

VALUE mat_shape(Args& args) {
  args.done();
  const cv::Mat& m = self_mat(args);
  List result;
  for (int i = 0; i < m.dims; ++i) result.push(put(m.size[i]));
  return result.value();
}

// A part of a Mat of CV_64F, CV_64S or CV_64U.
struct Part {
  const cv::Mat& mat;
  const uchar* data;
  int dim;
};
VALUE number_at(const Part& part, int i) {
  switch (part.mat.depth()) {
    case CV_64F: return rb_float_new(reinterpret_cast<const double*>(part.data)[i]);
    case CV_64U: return rb_ull2inum(reinterpret_cast<const uint64_t*>(part.data)[i]);
    default: return rb_ll2inum(reinterpret_cast<const int64_t*>(part.data)[i]);
  }
}
// Ruby may jump out of this, so nothing here can have a destructor. One protect() for all numbers is much
// faster than one for each.
VALUE nested(VALUE pointer) {
  const Part& part = *reinterpret_cast<const Part*>(pointer);
  bool pixel = part.dim == part.mat.dims;
  int size = pixel ? part.mat.channels() : part.mat.size[part.dim];
  if (pixel && size == 1) return number_at(part, 0);
  VALUE list = rb_ary_new_capa(size);
  for (int i = 0; i < size; ++i) {
    if (pixel) {
      rb_ary_push(list, number_at(part, i));
    } else {
      Part inner{part.mat, part.data + part.mat.step[part.dim] * i, part.dim + 1};
      rb_ary_push(list, nested(reinterpret_cast<VALUE>(&inner)));
    }
  }
  return list;
}
VALUE mat_to_a(Args& args) {
  args.done();
  cv::Mat wide = self_mat(args);
  int depth = wide.depth();
  bool real = is_real(depth);
  if (wide.empty()) return List().value();
  if (depth != CV_64S && depth != CV_64U) cv::Mat(wide).convertTo(wide, real ? CV_64F : CV_64S);
  Part all{wide, wide.data, 0};
  return protect(nested, reinterpret_cast<VALUE>(&all));
}

// Rows of numbers, or of one Array or point per element if type has several channels.
VALUE mat_from_array(Args& args) {
  Object list;
  int type;
  args.required("rows", list);
  args.required("type", type, symbols_mat_types);
  args.done();
  Items rows(list.value());
  checked_bytes(0, 0, type);
  int height = static_cast<int>(rows.size()), width = height ? static_cast<int>(numbers_of(rows[0]).size()) : 0;
  int cn = CV_MAT_CN(type), depth = CV_MAT_DEPTH(type);
  bool real = is_real(depth);
  checked_bytes(height, width, CV_64FC(cn));
  cv::Mat wide(height, width, CV_MAKETYPE(real ? CV_64F : CV_64S, cn)), result;
  for (int y = 0; y < height; ++y) {
    Items row = numbers_of(rows[y]);
    if (row.size() != width) throw std::invalid_argument("every row must have the same size");
    for (int x = 0; x < width; ++x) {
      auto read = [&](VALUE number, int i) {
        if (real) read_number(number, wide.ptr<double>(y, x)[i]);
        else read_number(number, wide.ptr<int64_t>(y, x)[i]);
      };
      if (cn == 1) {
        read(row[x], 0);
        continue;
      }
      Items element = numbers_of(row[x]);
      if (element.size() != cn) throw std::invalid_argument("expected " + std::to_string(cn) + " numbers per element");
      for (int i = 0; i < cn; ++i) read(element[i], i);
    }
  }
  wide.convertTo(result, depth);
  if (result.empty()) result.create(height, width, type);
  return put(std::move(result));
}

VALUE mat_from_points(Args& args) {
  Object points;
  args.required("points", points);
  args.done();
  cv::Mat result = points_of(Items(points.value()));
  result.convertTo(result, CV_32F);
  return put(std::move(result));
}

// ---- Contours ----

VALUE set_contour(VALUE self, std::vector<cv::Point>&& points) {
  check_frozen(self);
  Contour& contour = convert<Contour&>(self);
  if (!contour.points.empty()) throw Rice::Exception(rb_eTypeError, "already initialized");
  contour.points = std::move(points);
  return self;
}

VALUE contour_initialize(Args& args) {
  std::vector<cv::Point> points;
  args.required("points", points);
  args.done();
  return set_contour(args.self(), std::move(points));
}

const Contour& self_contour(const Args& args) { return convert<Contour&>(args.self()); }

VALUE contour_initialize_copy(Args& args) {
  Object other;
  args.required("other", other);
  args.done();
  if (!Data_Type<Contour>::is_descendant(other))
    throw Rice::Exception(rb_eTypeError, "expected a RbCV::Contour, got %s", rb_obj_classname(other));
  return set_contour(args.self(), std::vector<cv::Point>(convert<Contour&>(other).points));
}

VALUE contour_to_a(Args& args) {
  args.done();
  return put(std::vector<cv::Point>(self_contour(args).points));
}

VALUE contour_size(Args& args) {
  args.done();
  return put(self_contour(args).points.size());
}

// ---- Files ----

// A number, a String, a Mat, an Array, a Hash, or nil for a node that is missing.
VALUE node_value(const cv::FileNode& node, int depth = 0) {
  check(depth < 100, "the file is nested too deeply");
  if (node.isInt()) return put(static_cast<int64_t>(node));
  if (node.isReal()) return put(node.real());
  if (node.isString()) return put(node.string());
  if (node.isSeq()) {
    List list;
    for (const auto& child : node) list.push(node_value(child, depth + 1));
    return list.value();
  }
  if (!node.isMap()) return Qnil;
  if (is_matrix(node)) {
    check_matrix(node);
    return put(node.mat());
  }
  Hash map;
  for (const auto& child : node) protect(rb_hash_aset, map.value(), put(child.name()), node_value(child, depth + 1));
  return map.value();
}
VALUE file_node_value(Args& args) {
  Ref<cv::FileNode> self;
  args.receiver(self);
  args.done();
  return node_value(*self);
}

// The nodes in a list or a map. Reading them with [] would start from the first one each time.
VALUE file_node_children(Args& args) {
  Ref<cv::FileNode> self;
  args.receiver(self);
  args.done();
  List result;
  for (const auto& child : *self) {
    Object node(wrap(std::make_shared<cv::FileNode>(child)));
    instance<cv::FileNode>(node).storage = self.storage();
    result.push(node.value());
  }
  return result.value();
}

// ---- Windows ----

// A block that OpenCV calls. OpenCV keeps a pointer to it, so it stays until the program ends,
// but a new one for the same control takes its place.
struct Block {
  VALUE proc = Qnil;
};

Block* keep_block(const std::string& control) {
  static std::map<std::string, Block*> blocks;
  Block*& block = blocks[control];
  if (!block) {
    block = new Block;
    rb_gc_register_address(&block->proc);
  }
  block->proc = rb_block_given_p() ? protect(rb_block_proc) : Qnil;
  return block;
}

void call_block(void* block, std::initializer_list<int> values) {
  with_gvl([&] {
    VALUE proc = static_cast<Block*>(block)->proc;
    if (NIL_P(proc)) return;
    VALUE arguments = protect(rb_ary_new);
    for (int v : values) protect(rb_ary_push, arguments, INT2NUM(v));
    protect(rb_proc_call, proc, arguments);
  });
}

VALUE set_mouse_callback(Args& args) {
  std::string window;
  args.required("window_name", window);
  args.done();
  Block* block = keep_block("mouse/" + window);
  auto call = [](int event, int x, int y, int flags, void* b) { call_block(b, {event, x, y, flags}); };
  without_gvl([&] { cv::setMouseCallback(window, call, block); });
  return Qnil;
}

VALUE create_trackbar(Args& args) {
  std::string trackbar, window;
  int value, count;
  args.required("trackbar_name", trackbar);
  args.required("window_name", window);
  args.required("value", value);
  args.required("count", count);
  args.done();
  if (count < 0 || value < 0 || value > count) throw std::invalid_argument("value must be between 0 and count");
  Block* block = keep_block("trackbar/" + window + "/" + trackbar);
  VALUE proc = std::exchange(block->proc, Qnil);  // only for changes from now on
  auto call = [](int position, void* b) { call_block(b, {position}); };
  bool created = false;
  without_gvl([&] {
    created = cv::createTrackbar(trackbar, window, nullptr, count, call, block);
    if (created) cv::setTrackbarPos(trackbar, window, value);
  });
  check(created, "cannot create the trackbar; there is no such window");
  block->proc = proc;
  return Qnil;
}

const Symbols button_types{true, {{"push_button", cv::QT_PUSH_BUTTON}, {"checkbox", cv::QT_CHECKBOX},
                                  {"radiobox", cv::QT_RADIOBOX}, {"new_buttonbar", cv::QT_NEW_BUTTONBAR}}};

VALUE create_button(Args& args) {
  std::string name;
  int type = cv::QT_PUSH_BUTTON;
  bool pressed = false;
  args.required("bar_name", name);
  args.optional("type", type, button_types);
  args.optional("initial_button_state", pressed);
  args.done();
  Block* block = keep_block("button/" + name);
  auto call = [](int state, void* b) { call_block(b, {state}); };
  without_gvl([&] { cv::createButton(name, call, block, type, pressed); });
  return Qnil;
}

void handle_exception() {
  try {
    throw;
  } catch (const cv::Exception& e) {
    throw Exception(rb_eError, "%s", e.what());
  }
}

}  // namespace

void init() {
  detail::Registries::instance.handlers.set(handle_exception);
  rb_mRbCV = define_module("RbCV");
  rb_eError = define_class_under(rb_mRbCV, "Error", rb_eStandardError);
  rb_mRbCV.const_set("OPENCV_VERSION", String(cv::getVersionString()));

  const std::pair<const char*, int> depths[] = {
    {"8U", CV_8U}, {"8S", CV_8S}, {"16U", CV_16U}, {"16S", CV_16S},
    {"32S", CV_32S}, {"32F", CV_32F}, {"64F", CV_64F}, {"16F", CV_16F},
    {"16BF", CV_16BF}, {"Bool", CV_Bool}, {"64U", CV_64U}, {"64S", CV_64S}, {"32U", CV_32U}};
  for (auto& [name, depth] : depths)
    for (int cn = 1; cn <= 4; ++cn)
      rb_mRbCV.const_set("CV_" + std::string(name) + "C" + std::to_string(cn),
                         detail::to_ruby(CV_MAKETYPE(depth, cn)));

  rb_cContour = define_class_under<Contour>(rb_mRbCV, "Contour");
  rb_cMat = define_class_under<Mat>(rb_mRbCV, "Mat");

  // Defined in lib/rbcv.rb.
  rb_cPoint = Class(rb_mRbCV.const_get("Point"));
  rb_cPoint3 = Class(rb_mRbCV.const_get("Point3"));
  rb_cSize = Class(rb_mRbCV.const_get("Size"));
  rb_cRect = Class(rb_mRbCV.const_get("Rect"));
  rb_cTermCriteria = Class(rb_mRbCV.const_get("TermCriteria"));
  rb_cDetectedFace = Class(rb_mRbCV.const_get("DetectedFace"));
  rb_cLineSegment = Class(rb_mRbCV.const_get("LineSegment"));
  rb_cConnectedComponent = Class(rb_mRbCV.const_get("ConnectedComponent"));
  rb_cRotatedRect = Class(rb_mRbCV.const_get("RotatedRect"));
  rb_cKeyPoint = Class(rb_mRbCV.const_get("KeyPoint"));
  rb_cDMatch = Class(rb_mRbCV.const_get("DMatch"));
  init_generated();

  // Not with define_method of Rice: it finds methods by the address of their class, which GC.compact can change.
  using Methods = std::initializer_list<std::pair<const char*, VALUE (*)(int, VALUE*, VALUE)>>;
  auto define = [](VALUE owner, Methods class_methods, Methods methods) {
    for (auto& [name, function] : class_methods)
      protect(rb_define_singleton_method, owner, name, RUBY_METHOD_FUNC(function), -1);
    for (auto& [name, function] : methods) protect(rb_define_method, owner, name, RUBY_METHOD_FUNC(function), -1);
  };
  // lib/rbcv.rb has more.
  rb_define_alloc_func(rb_cContour, allocate_data<Contour>);
  rb_define_alloc_func(rb_cMat, allocate_data<Mat>);
  define(rb_cContour, {},
         {{"initialize", method<contour_initialize>}, {"initialize_copy", method<contour_initialize_copy>}, {"to_a", method<contour_to_a>}, {"size", method<contour_size>}});
  define(rb_cMat,
         {{"from_binary", method<mat_from_binary>}, {"from_array", method<mat_from_array>},
          {"from_points", method<mat_from_points>}},
         {{"initialize", method<mat_initialize>}, {"initialize_copy", method<mat_initialize_copy>},
          {"rows", method<mat_number<rows>>}, {"cols", method<mat_number<cols>>}, {"shape", method<mat_shape>},
          {"width", method<mat_number<cols>>}, {"height", method<mat_number<rows>>}, {"size", method<mat_size>},
          {"channels", method<mat_number<channels>>}, {"type", method<mat_number<type>>}, {"empty?", method<mat_empty>},
          {"==", method<mat_equal>}, {"inspect", method<mat_inspect>},
          {"to_binary", method<mat_to_binary>}, {"to_a", method<mat_to_a>}, {"crop", method<mat_crop, mat_crop_rect>},
          {"convert_to", method<mat_convert_to>},
          {"[]", method<mat_at>}, {"[]=", method<mat_set_at>}, {"fill", method<mat_fill>}});
  define(class_of<cv::FileNode>, {}, {{"children", method<file_node_children>}, {"value", method<file_node_value>}});
  define(rb_mRbCV, {{"set_mouse_callback", method<set_mouse_callback>}, {"create_trackbar", method<create_trackbar>},
                    {"create_button", method<create_button>}}, {});
}

}  // namespace rbcv

extern "C" {
RUBY_FUNC_EXPORTED void Init_rbcv();
}

void Init_rbcv() {
  rbcv::init();
}
