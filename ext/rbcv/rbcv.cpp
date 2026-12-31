#include "rbcv.hpp"
#include <opencv2/highgui.hpp>
#include <cstring>
#include <map>

using namespace Rice;

namespace rbcv {

Class rb_eError, rb_cMat, rb_cContour, rb_cRotatedRect, rb_cKeyPoint, rb_cDMatch;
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

void set_flann_param(cvflann::IndexParams& params, const std::string& name, VALUE value) {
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
    params[name] = n;
  } else if (auto found = floats.find(name); found != floats.end()) {
    float n;
    get(value, n);
    if (!(n >= 0 && n <= found->second)) throw std::invalid_argument(name + " is out of range");
    params[name] = n;
  } else if (name == "algorithm") {
    cvflann::flann_algorithm_t algorithm;
    get(value, algorithm);
    params[name] = algorithm;
  } else if (name == "centers_init") {
    cvflann::flann_centers_init_t centers;
    get(value, centers);
    params[name] = centers;
  } else if (name == "sorted" || name == "explore_all_trees" || name == "reorder") {
    bool on;
    get(value, on);
    params[name] = on;
  } else if (name == "filename") {
    std::string path;
    get_path(value, path);
    params[name] = path;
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

Mat mat_new(int rows, int cols, int type) {
  size_t bytes = checked_bytes(rows, cols, type);
  cv::Mat m(rows, cols, type);
  if (bytes) std::memset(m.data, 0, bytes);  // setTo() rejects more than 4 channels
  return Mat(std::move(m));
}

Mat mat_from_binary(String data, int rows, int cols, int type) {
  size_t bytes = checked_bytes(rows, cols, type);
  VALUE s = data.value();
  size_t given = RSTRING_LEN(s);
  if (given != bytes)
    throw std::invalid_argument("expected " + std::to_string(bytes) + " bytes, got " + std::to_string(given));
  cv::Mat m(rows, cols, type);
  if (bytes) std::memcpy(m.data, RSTRING_PTR(s), bytes);
  RB_GC_GUARD(s);
  return Mat(std::move(m));
}

Object mat_to_binary(const Mat& self) {
  cv::Mat m = self.m.isContinuous() ? self.m : self.m.clone();
  return Object(detail::protect(rb_str_new, reinterpret_cast<const char*>(m.data),
                                static_cast<long>(m.total() * m.elemSize())));
}

// Copies the pixels, so the result does not share memory with self.
Mat mat_crop(const Mat& self, int x, int y, int width, int height) {
  // OpenCV's own check overflows on huge sizes, so compare by subtracting.
  if (x < 0 || y < 0 || width <= 0 || height <= 0 || width > self.m.cols - x || height > self.m.rows - y)
    throw std::invalid_argument("crop area is outside the image");
  return Mat(self.m(cv::Rect(x, y, width, height)).clone());
}

// ---- Pixels: mat[x, y] => one number per channel ----

template <typename T>
Array numbers(const cv::Mat& pixel) {
  Array result;
  for (int i = 0; i < pixel.channels(); ++i) result.push(pixel.ptr<T>()[i]);
  return result;
}

Array mat_at(const Mat& self, int x, int y) {
  const cv::Mat& m = self.m;
  if (x < 0 || y < 0 || x >= m.cols || y >= m.rows)
    throw std::out_of_range("pixel is outside the image");
  cv::Mat pixel = m(cv::Rect(x, y, 1, 1)), wide;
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

Array mat_shape(const Mat& self) {
  Array result;
  for (int i = 0; i < self.m.dims; ++i) result.push(self.m.size[i]);
  return result;
}

// wide: CV_64F, CV_64S or CV_64U
VALUE element(const cv::Mat& wide, const uchar* p) {
  int n = wide.channels();
  auto number = [&](int i) {
    switch (wide.depth()) {
      case CV_64F: return put(reinterpret_cast<const double*>(p)[i]);
      case CV_64U: return put(reinterpret_cast<const uint64_t*>(p)[i]);
      default: return put(reinterpret_cast<const int64_t*>(p)[i]);
    }
  };
  if (n == 1) return number(0);
  Array a;
  for (int i = 0; i < n; ++i) a.push(Object(number(i)));
  return a.value();
}
VALUE nested(const cv::Mat& wide, const uchar* p, int dim) {
  if (dim == wide.dims) return element(wide, p);
  Array a;
  for (int i = 0; i < wide.size[dim]; ++i) a.push(Object(nested(wide, p + wide.step[dim] * i, dim + 1)));
  return a.value();
}
Object mat_to_a(const Mat& self) {
  int depth = self.m.depth();
  bool real = depth == CV_16F || depth == CV_16BF || depth == CV_32F || depth == CV_64F;
  cv::Mat wide = self.m;
  if (wide.empty()) return Array();
  if (depth != CV_64S && depth != CV_64U) self.m.convertTo(wide, real ? CV_64F : CV_64S);
  return Object(nested(wide, wide.data, 0));
}

// Rows of numbers, or of one Array per element if type has several channels.
Mat mat_from_array(Array rows, int type) {
  checked_bytes(0, 0, type);
  int height = static_cast<int>(rows.size()), width = height ? static_cast<int>(Array(rows[0]).size()) : 0;
  int cn = CV_MAT_CN(type), depth = CV_MAT_DEPTH(type);
  bool real = depth == CV_16F || depth == CV_16BF || depth == CV_32F || depth == CV_64F;
  checked_bytes(height, width, CV_64FC(cn));
  cv::Mat wide(height, width, CV_MAKETYPE(real ? CV_64F : CV_64S, cn)), result;
  for (int y = 0; y < height; ++y) {
    Array row(rows[y]);
    if (row.size() != width) throw std::invalid_argument("every row must have the same size");
    for (int x = 0; x < width; ++x) {
      std::vector<VALUE> numbers{row[x].value()};
      if (cn > 1) {
        Array pixel(row[x]);
        if (pixel.size() != cn) throw std::invalid_argument("expected " + std::to_string(cn) + " numbers per element");
        numbers.clear();
        for (int i = 0; i < cn; ++i) numbers.push_back(pixel[i].value());
      }
      for (int i = 0; i < cn; ++i) {
        if (real) wide.ptr<double>(y, x)[i] = convert<double>(numbers[i]);
        else wide.ptr<int64_t>(y, x)[i] = convert<int64_t>(numbers[i]);
      }
    }
  }
  wide.convertTo(result, depth);
  if (result.empty()) result.create(height, width, type);
  return Mat(std::move(result));
}

// ---- Contours ----

Contour contour_new(Array points) {
  Contour result;
  get(points.value(), result.points);
  return result;
}

Object contour_to_a(const Contour& self) { return Object(put(std::vector<cv::Point>(self.points))); }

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

VALUE create_button(Args& args) {
  std::string name;
  int type = cv::QT_PUSH_BUTTON;
  bool pressed = false;
  args.required("bar_name", name);
  args.optional("type", type);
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

  // Enumerable and == are in lib/rbcv.rb.
  rb_cContour = define_class_under<Contour>(rb_mRbCV, "Contour")
    .define_singleton_function("new", &contour_new, Arg("points"))
    .define_method("to_a", &contour_to_a)
    .define_method("size", [](const Contour& s) { return s.points.size(); });

  rb_cMat = define_class_under<Mat>(rb_mRbCV, "Mat")
    .define_singleton_function("new", &mat_new, Arg("rows"), Arg("cols"), Arg("type") = static_cast<int>(CV_8UC1))
    .define_singleton_function("from_binary", &mat_from_binary, Arg("data"), Arg("rows"), Arg("cols"),
                               Arg("type") = static_cast<int>(CV_8UC1))
    .define_singleton_function("from_array", &mat_from_array, Arg("rows"), Arg("type"))
    .define_method("rows", [](const Mat& s) { return s.m.rows; })
    .define_method("cols", [](const Mat& s) { return s.m.cols; })
    .define_method("shape", &mat_shape)
    .define_method("channels", [](const Mat& s) { return s.m.channels(); })
    .define_method("type", [](const Mat& s) { return s.m.type(); })
    .define_method("empty?", [](const Mat& s) { return s.m.empty(); })
    .define_method("clone", [](const Mat& s) { return Mat(s.m.clone()); })
    .define_method("dup", [](const Mat& s) { return Mat(s.m.clone()); })
    .define_method("to_binary", &mat_to_binary)
    .define_method("to_a", &mat_to_a)
    .define_method("crop", &mat_crop, Arg("x"), Arg("y"), Arg("width"), Arg("height"))
    .define_method("[]", &mat_at, Arg("x"), Arg("y"));

  // Defined in lib/rbcv.rb.
  rb_cRotatedRect = Class(rb_mRbCV.const_get("RotatedRect"));
  rb_cKeyPoint = Class(rb_mRbCV.const_get("KeyPoint"));
  rb_cDMatch = Class(rb_mRbCV.const_get("DMatch"));
  init_generated();

  const std::pair<const char*, VALUE (*)(int, VALUE*, VALUE)> windows[] = {
    {"set_mouse_callback", method<set_mouse_callback>}, {"create_trackbar", method<create_trackbar>},
    {"create_button", method<create_button>}};
  for (auto& [name, function] : windows)
    detail::protect(rb_define_singleton_method, rb_mRbCV.value(), name, RUBY_METHOD_FUNC(function), -1);
}

}  // namespace rbcv

extern "C" {
RUBY_FUNC_EXPORTED void Init_rbcv();
}

void Init_rbcv() {
  rbcv::init();
}
