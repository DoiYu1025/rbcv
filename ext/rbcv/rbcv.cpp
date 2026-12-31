#include <rice/rice.hpp>
#include <ruby/thread.h>
#include <opencv2/core.hpp>
#include <opencv2/geometry.hpp>
#include <opencv2/imgcodecs.hpp>
#include <opencv2/imgproc.hpp>
#include <opencv2/videoio.hpp>
#include <cstdint>
#include <cstring>
#include <exception>
#include <memory>
#include <stdexcept>
#include <string>
#include <utility>
#include <vector>

using namespace Rice;

namespace {

Class rb_eError;

// Owns a cv::Mat and reports its pixel memory to Ruby's GC.
// Construct only while holding the GVL.
struct Mat {
  cv::Mat m;
  ssize_t bytes;

  explicit Mat(cv::Mat&& src) : m(std::move(src)), bytes(m.total() * m.elemSize()) {
    rb_gc_adjust_memory_usage(bytes);
    // The call above only counts; Ruby checks the count on its own malloc.
    // Without this, a loop that only makes Mats never triggers GC.
    ruby_xfree(ruby_xmalloc(1));
  }
  Mat(Mat&& o) noexcept : m(std::move(o.m)), bytes(std::exchange(o.bytes, 0)) {}
  Mat(const Mat&) = delete;
  Mat& operator=(const Mat&) = delete;
  ~Mat() { if (bytes) rb_gc_adjust_memory_usage(-bytes); }
};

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

void* release_gvl(void* (*fn)(void*), void* arg) {
  return rb_thread_call_without_gvl(fn, arg, nullptr, nullptr);
}

// Runs f with the GVL released. f must not touch Ruby. protect() turns a pending
// Thread#raise/kill into a C++ exception, so destructors still run.
template <typename F>
void without_gvl(F f) {
  std::exception_ptr error;
  auto body = [&] {
    try { f(); } catch (...) { error = std::current_exception(); }
  };
  void* (*trampoline)(void*) = [](void* p) -> void* {
    (*static_cast<decltype(body)*>(p))();
    return nullptr;
  };
  detail::protect(&release_gvl, trampoline, static_cast<void*>(&body));
  if (error) std::rethrow_exception(error);
}

// f(src, dst) without the GVL; dst becomes the new Mat.
template <typename F>
Mat filter(const Mat& self, F f) {
  cv::Mat src = self.m, dst;
  without_gvl([&] { f(src, dst); });
  return Mat(std::move(dst));
}

// ---- Ruby -> OpenCV values ----

template <typename T>
T convert(VALUE v) { return detail::From_Ruby<T>().convert(v); }

cv::Point to_point(VALUE v) {
  Array a(v);
  if (a.size() != 2) throw std::invalid_argument("a point must be [x, y]");
  return {convert<int>(a[0].value()), convert<int>(a[1].value())};
}

// 128 or [b, g, r] or [b, g, r, a]
cv::Scalar to_scalar(Object o) {
  if (!RB_TYPE_P(o.value(), T_ARRAY)) return cv::Scalar(convert<double>(o.value()));
  Array a(o);
  if (a.size() < 1 || a.size() > 4) throw std::invalid_argument("a color must have 1 to 4 values");
  cv::Scalar s;
  for (long i = 0; i < a.size(); ++i) s[static_cast<int>(i)] = convert<double>(a[i].value());
  return s;
}

struct Contour {
  std::vector<cv::Point> points;
};

// A Contour or [[x, y], ...]
Contour to_points(VALUE v) {
  if (Data_Type<Contour>::is_descendant(v)) return convert<Contour&>(v);
  Array a(v);
  Contour result;
  for (long i = 0; i < a.size(); ++i) result.points.push_back(to_point(a[i].value()));
  return result;
}

Array from_points(const std::vector<cv::Point>& points) {
  Array result;
  for (auto& p : points) {
    Array point;
    point.push(p.x);
    point.push(p.y);
    result.push(point);
  }
  return result;
}

// Accepts String and Pathname, rejects NUL bytes.
std::string to_path(Object o) {
  VALUE v = detail::protect(rb_get_path, o.value());
  std::string s(RSTRING_PTR(v), RSTRING_LEN(v));
  RB_GC_GUARD(v);
  return s;
}

// ---- Image files ----

Mat imread(Object path, int flags) {
  std::string file = to_path(path);
  cv::Mat m;
  without_gvl([&] { m = cv::imread(file, flags); });
  if (m.empty()) throw Exception(rb_eError, "cannot read image: %s", file.c_str());
  return Mat(std::move(m));
}

Mat imdecode(String data, int flags) {
  VALUE s = data.value();
  std::vector<uchar> buf(RSTRING_PTR(s), RSTRING_PTR(s) + RSTRING_LEN(s));
  RB_GC_GUARD(s);
  cv::Mat m;
  if (!buf.empty()) without_gvl([&] { m = cv::imdecode(buf, flags); });
  if (m.empty()) throw Exception(rb_eError, "cannot decode image");
  return Mat(std::move(m));
}

Object mat_imwrite(Object self, Object path) {
  cv::Mat m = convert<Mat&>(self.value()).m;
  std::string file = to_path(path);
  bool ok = false;
  without_gvl([&] { ok = cv::imwrite(file, m); });
  if (!ok) throw Exception(rb_eError, "cannot write image: %s", file.c_str());
  return self;
}

Object mat_imencode(const Mat& self, String extension) {
  std::string ext = extension.str();
  cv::Mat m = self.m;
  std::vector<uchar> buf;
  bool ok = false;
  without_gvl([&] { ok = cv::imencode(ext, m, buf); });
  if (!ok) throw Exception(rb_eError, "cannot encode image as %s", ext.c_str());
  return Object(detail::protect(rb_str_new, reinterpret_cast<const char*>(buf.data()), static_cast<long>(buf.size())));
}

// ---- Filters: each returns a new Mat ----

Mat mat_resize(const Mat& self, int width, int height, int interpolation) {
  return filter(self, [=](auto& s, auto& d) { cv::resize(s, d, {width, height}, 0, 0, interpolation); });
}
Mat mat_cvt_color(const Mat& self, int code) {
  return filter(self, [=](auto& s, auto& d) { cv::cvtColor(s, d, code); });
}
Mat mat_gaussian_blur(const Mat& self, int ksize, double sigma) {
  return filter(self, [=](auto& s, auto& d) { cv::GaussianBlur(s, d, {ksize, ksize}, sigma); });
}
Mat mat_threshold(const Mat& self, double thresh, double maxval, int type) {
  return filter(self, [=](auto& s, auto& d) { cv::threshold(s, d, thresh, maxval, type); });
}
Mat mat_canny(const Mat& self, double low, double high) {
  return filter(self, [=](auto& s, auto& d) { cv::Canny(s, d, low, high); });
}

Mat mat_median_blur(const Mat& self, int ksize) {
  return filter(self, [=](auto& s, auto& d) { cv::medianBlur(s, d, ksize); });
}
Mat mat_adaptive_threshold(const Mat& self, int block_size, double c, double maxval, int method, int type) {
  return filter(self, [=](auto& s, auto& d) { cv::adaptiveThreshold(s, d, maxval, method, type, block_size, c); });
}
Mat mat_morphology(const Mat& self, int op, int ksize, int iterations) {
  return filter(self, [=](auto& s, auto& d) {
    cv::morphologyEx(s, d, op, cv::getStructuringElement(cv::MORPH_RECT, {ksize, ksize}), {-1, -1}, iterations);
  });
}
Mat mat_erode(const Mat& self, int ksize, int iterations) {
  return mat_morphology(self, cv::MORPH_ERODE, ksize, iterations);
}
Mat mat_dilate(const Mat& self, int ksize, int iterations) {
  return mat_morphology(self, cv::MORPH_DILATE, ksize, iterations);
}
Mat mat_in_range(const Mat& self, Object lower, Object upper) {
  cv::Scalar lo = to_scalar(lower), hi = to_scalar(upper);
  return filter(self, [=](auto& s, auto& d) { cv::inRange(s, lo, hi, d); });
}
Mat mat_flip(const Mat& self, int code) {
  return filter(self, [=](auto& s, auto& d) { cv::flip(s, d, code); });
}
Mat mat_rotate(const Mat& self, int code) {
  if (code < cv::ROTATE_90_CLOCKWISE || code > cv::ROTATE_90_COUNTERCLOCKWISE)
    throw std::invalid_argument("invalid rotate code");
  return filter(self, [=](auto& s, auto& d) { cv::rotate(s, d, code); });
}

// Copies the pixels, so the result does not share memory with self.
Mat mat_crop(const Mat& self, int x, int y, int width, int height) {
  // OpenCV's own check overflows on huge sizes, so compare by subtracting.
  if (x < 0 || y < 0 || width <= 0 || height <= 0 || width > self.m.cols - x || height > self.m.rows - y)
    throw std::invalid_argument("crop area is outside the image");
  return filter(self, [=](auto& s, auto& d) { s(cv::Rect(x, y, width, height)).copyTo(d); });
}

double mat_otsu_threshold(const Mat& self) {
  cv::Mat src = self.m, dst;
  double value = 0;
  without_gvl([&] { value = cv::threshold(src, dst, 0, 255, cv::THRESH_BINARY | cv::THRESH_OTSU); });
  return value;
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

// ---- Contours ----

Array mat_find_contours(const Mat& self, int mode, int method) {
  cv::Mat src = self.m;
  std::vector<std::vector<cv::Point>> contours;
  // OpenCV has segfaulted (4.10) on an empty image with CHAIN_LINK_RUNS (method 5).
  if (!src.empty()) without_gvl([&] { cv::findContours(src, contours, mode, method); });
  Array result;
  for (auto& contour : contours)
    result.push(Object(detail::To_Ruby<Contour>().convert(Contour{std::move(contour)})));
  return result;
}

Contour contour_new(Array points) { return to_points(points.value()); }

Array contour_to_a(const Contour& self) { return from_points(self.points); }

Array contour_bounding_rect(const Contour& self) {
  cv::Rect r = cv::boundingRect(self.points);
  Array result;
  for (int v : {r.x, r.y, r.width, r.height}) result.push(v);
  return result;
}

Contour contour_approx_poly(const Contour& self, double epsilon, bool closed) {
  Contour result;
  cv::approxPolyDP(self.points, result.points, epsilon, closed);
  return result;
}

// ---- Drawing: modifies the receiver and returns it ----

cv::Mat& writable(Object self) {
  if (self.is_frozen()) detail::protect(rb_error_frozen_object, self.value());
  return convert<Mat&>(self.value()).m;
}

Object mat_line(Object self, Array from, Array to, Object color, int thickness) {
  cv::line(writable(self), to_point(from), to_point(to), to_scalar(color), thickness);
  return self;
}
Object mat_rectangle(Object self, Array from, Array to, Object color, int thickness) {
  cv::rectangle(writable(self), to_point(from), to_point(to), to_scalar(color), thickness);
  return self;
}
Object mat_circle(Object self, Array center, int radius, Object color, int thickness) {
  cv::circle(writable(self), to_point(center), radius, to_scalar(color), thickness);
  return self;
}
Object mat_put_text(Object self, String text, Array origin, Object color, double scale, int thickness, int font) {
  cv::putText(writable(self), text.str(), to_point(origin), font, scale, to_scalar(color), thickness);
  return self;
}
Object mat_draw_contours(Object self, Array contours, Object color, int thickness) {
  std::vector<std::vector<cv::Point>> cs;
  for (long i = 0; i < contours.size(); ++i) {
    cs.push_back(to_points(contours[i].value()).points);
  }
  cv::drawContours(writable(self), cs, -1, to_scalar(color), thickness);
  return self;
}

// ---- Video ----

struct VideoCapture {
  cv::VideoCapture cap;
  bool busy = false;  // guarded by the GVL
};

// cv::VideoCapture is not thread-safe, and read() releases the GVL.
struct InUse {
  VideoCapture& v;
  explicit InUse(VideoCapture& v) : v(v) {
    if (v.busy) throw Exception(rb_eError, "video is in use by another thread");
    v.busy = true;
  }
  ~InUse() { v.busy = false; }
};

void check_open(const VideoCapture& v) {
  if (!v.cap.isOpened()) throw Exception(rb_eError, "video is closed");
}

// source: a file path, a URL or a camera number
VideoCapture* video_new(Object source) {
  auto v = std::make_unique<VideoCapture>();
  if (RB_INTEGER_TYPE_P(source.value())) {
    int index = convert<int>(source.value());
    without_gvl([&] { v->cap.open(index); });
    if (!v->cap.isOpened()) throw Exception(rb_eError, "cannot open camera: %d", index);
  } else {
    std::string path = to_path(source);
    without_gvl([&] { v->cap.open(path); });
    if (!v->cap.isOpened()) throw Exception(rb_eError, "cannot open video: %s", path.c_str());
  }
  return v.release();
}

Object video_read(VideoCapture& self) {
  InUse guard(self);
  check_open(self);
  cv::Mat frame;
  without_gvl([&] { self.cap.read(frame); });
  if (frame.empty()) return Object(Qnil);
  return Object(detail::To_Ruby<Mat>().convert(Mat(std::move(frame))));
}

double video_get(VideoCapture& self, int prop) {
  InUse guard(self);
  check_open(self);
  return self.cap.get(prop);
}

bool video_set(VideoCapture& self, int prop, double value) {
  InUse guard(self);
  check_open(self);
  return self.cap.set(prop, value);
}

void video_close(VideoCapture& self) {
  InUse guard(self);
  self.cap.release();
}

void handle_exception() {
  try {
    throw;
  } catch (const cv::Exception& e) {
    throw Exception(rb_eError, "%s", e.what());
  }
}

}  // namespace

extern "C" {
RUBY_FUNC_EXPORTED void Init_rbcv();
}

void Init_rbcv() {
  detail::Registries::instance.handlers.set(handle_exception);
  Module rb_mRbCV = define_module("RbCV");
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

#define CV_CONST(name) rb_mRbCV.const_set(#name, detail::to_ruby(static_cast<int>(cv::name)))
  CV_CONST(IMREAD_UNCHANGED);
  CV_CONST(IMREAD_GRAYSCALE);
  CV_CONST(IMREAD_COLOR);
  CV_CONST(INTER_NEAREST);
  CV_CONST(INTER_LINEAR);
  CV_CONST(INTER_CUBIC);
  CV_CONST(INTER_AREA);
  CV_CONST(INTER_LANCZOS4);
  CV_CONST(COLOR_BGR2GRAY);
  CV_CONST(COLOR_GRAY2BGR);
  CV_CONST(COLOR_BGR2RGB);
  CV_CONST(COLOR_RGB2BGR);
  CV_CONST(COLOR_BGR2BGRA);
  CV_CONST(COLOR_BGRA2BGR);
  CV_CONST(COLOR_BGR2HSV);
  CV_CONST(COLOR_HSV2BGR);
  CV_CONST(COLOR_BGR2Lab);
  CV_CONST(COLOR_Lab2BGR);
  CV_CONST(COLOR_BGR2YCrCb);
  CV_CONST(COLOR_YCrCb2BGR);
  CV_CONST(THRESH_BINARY);
  CV_CONST(THRESH_BINARY_INV);
  CV_CONST(THRESH_TRUNC);
  CV_CONST(THRESH_TOZERO);
  CV_CONST(THRESH_TOZERO_INV);
  CV_CONST(THRESH_OTSU);
  CV_CONST(THRESH_TRIANGLE);
  CV_CONST(MORPH_OPEN);
  CV_CONST(MORPH_CLOSE);
  CV_CONST(MORPH_GRADIENT);
  CV_CONST(MORPH_TOPHAT);
  CV_CONST(MORPH_BLACKHAT);
  CV_CONST(ADAPTIVE_THRESH_MEAN_C);
  CV_CONST(ADAPTIVE_THRESH_GAUSSIAN_C);
  CV_CONST(ROTATE_90_CLOCKWISE);
  CV_CONST(ROTATE_180);
  CV_CONST(ROTATE_90_COUNTERCLOCKWISE);
  CV_CONST(RETR_EXTERNAL);
  CV_CONST(RETR_LIST);
  CV_CONST(RETR_CCOMP);
  CV_CONST(RETR_TREE);
  CV_CONST(CHAIN_APPROX_NONE);
  CV_CONST(CHAIN_APPROX_SIMPLE);
  CV_CONST(FONT_HERSHEY_SIMPLEX);
  CV_CONST(FONT_HERSHEY_PLAIN);
  CV_CONST(FONT_HERSHEY_DUPLEX);
  CV_CONST(FONT_HERSHEY_COMPLEX);
  CV_CONST(FILLED);
  CV_CONST(CAP_PROP_POS_MSEC);
  CV_CONST(CAP_PROP_POS_FRAMES);
  CV_CONST(CAP_PROP_FRAME_WIDTH);
  CV_CONST(CAP_PROP_FRAME_HEIGHT);
  CV_CONST(CAP_PROP_FPS);
  CV_CONST(CAP_PROP_FRAME_COUNT);
#undef CV_CONST

  // Enumerable and == are in lib/rbcv.rb.
  define_class_under<Contour>(rb_mRbCV, "Contour")
    .define_singleton_function("new", &contour_new, Arg("points"))
    .define_method("to_a", &contour_to_a)
    .define_method("size", [](const Contour& s) { return s.points.size(); })
    .define_method("area", [](const Contour& s) { return cv::contourArea(s.points); })
    .define_method("arc_length", [](const Contour& s, bool closed) { return cv::arcLength(s.points, closed); },
                   Arg("closed") = true)
    .define_method("bounding_rect", &contour_bounding_rect)
    .define_method("approx_poly", &contour_approx_poly, Arg("epsilon"), Arg("closed") = true);

  define_class_under<Mat>(rb_mRbCV, "Mat")
    .define_singleton_function("new", &mat_new, Arg("rows"), Arg("cols"), Arg("type") = static_cast<int>(CV_8UC1))
    .define_singleton_function("from_binary", &mat_from_binary, Arg("data"), Arg("rows"), Arg("cols"),
                               Arg("type") = static_cast<int>(CV_8UC1))
    .define_singleton_function("imread", &imread, Arg("path"), Arg("flags") = static_cast<int>(cv::IMREAD_COLOR))
    .define_singleton_function("imdecode", &imdecode, Arg("data"), Arg("flags") = static_cast<int>(cv::IMREAD_COLOR))
    .define_method("rows", [](const Mat& s) { return s.m.rows; })
    .define_method("cols", [](const Mat& s) { return s.m.cols; })
    .define_method("channels", [](const Mat& s) { return s.m.channels(); })
    .define_method("type", [](const Mat& s) { return s.m.type(); })
    .define_method("empty?", [](const Mat& s) { return s.m.empty(); })
    .define_method("clone", [](const Mat& s) { return Mat(s.m.clone()); })
    .define_method("dup", [](const Mat& s) { return Mat(s.m.clone()); })
    .define_method("to_binary", &mat_to_binary)
    .define_method("imwrite", &mat_imwrite, Arg("path"))
    .define_method("imencode", &mat_imencode, Arg("ext"))
    .define_method("resize", &mat_resize, Arg("width"), Arg("height"),
                   Arg("interpolation") = static_cast<int>(cv::INTER_LINEAR))
    .define_method("cvt_color", &mat_cvt_color, Arg("code"))
    .define_method("gaussian_blur", &mat_gaussian_blur, Arg("ksize"), Arg("sigma") = 0.0)
    .define_method("threshold", &mat_threshold, Arg("thresh"), Arg("maxval") = 255.0,
                   Arg("type") = static_cast<int>(cv::THRESH_BINARY))
    .define_method("canny", &mat_canny, Arg("low"), Arg("high"))
    .define_method("median_blur", &mat_median_blur, Arg("ksize"))
    .define_method("adaptive_threshold", &mat_adaptive_threshold, Arg("block_size"), Arg("c"), Arg("maxval") = 255.0,
                   Arg("method") = static_cast<int>(cv::ADAPTIVE_THRESH_GAUSSIAN_C),
                   Arg("type") = static_cast<int>(cv::THRESH_BINARY))
    .define_method("otsu_threshold", &mat_otsu_threshold)
    .define_method("erode", &mat_erode, Arg("ksize"), Arg("iterations") = 1)
    .define_method("dilate", &mat_dilate, Arg("ksize"), Arg("iterations") = 1)
    .define_method("morphology", &mat_morphology, Arg("op"), Arg("ksize"), Arg("iterations") = 1)
    .define_method("in_range", &mat_in_range, Arg("lower"), Arg("upper"))
    .define_method("flip", &mat_flip, Arg("code"))
    .define_method("rotate", &mat_rotate, Arg("code"))
    .define_method("crop", &mat_crop, Arg("x"), Arg("y"), Arg("width"), Arg("height"))
    .define_method("[]", &mat_at, Arg("x"), Arg("y"))
    .define_method("find_contours", &mat_find_contours, Arg("mode") = static_cast<int>(cv::RETR_EXTERNAL),
                   Arg("method") = static_cast<int>(cv::CHAIN_APPROX_SIMPLE))
    .define_method("line", &mat_line, Arg("from"), Arg("to"), Arg("color"), Arg("thickness") = 1)
    .define_method("rectangle", &mat_rectangle, Arg("from"), Arg("to"), Arg("color"), Arg("thickness") = 1)
    .define_method("circle", &mat_circle, Arg("center"), Arg("radius"), Arg("color"), Arg("thickness") = 1)
    .define_method("put_text", &mat_put_text, Arg("text"), Arg("origin"), Arg("color"), Arg("scale") = 1.0,
                   Arg("thickness") = 1, Arg("font") = static_cast<int>(cv::FONT_HERSHEY_SIMPLEX))
    .define_method("draw_contours", &mat_draw_contours, Arg("contours"), Arg("color"), Arg("thickness") = 1);

  // Enumerable, open and the property readers are in lib/rbcv.rb.
  define_class_under<VideoCapture>(rb_mRbCV, "VideoCapture")
    .define_singleton_function("new", &video_new, Arg("source"), Return().takeOwnership())
    .define_method("read", &video_read)
    .define_method("get", &video_get, Arg("prop"))
    .define_method("set", &video_set, Arg("prop"), Arg("value"))
    .define_method("open?", [](const VideoCapture& v) { return v.cap.isOpened(); })
    .define_method("close", &video_close);
}
