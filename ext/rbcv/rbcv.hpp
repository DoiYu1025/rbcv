// Shared by rbcv.cpp (written by hand) and generated.cpp (written by bin/generate-bindings).
#pragma once
#include <rice/rice.hpp>
#include <ruby/thread.h>
#include <opencv2/core.hpp>
#include <cmath>
#include <cstdint>
#include <exception>
#include <initializer_list>
#include <limits>
#include <stdexcept>
#include <string>
#include <type_traits>
#include <utility>
#include <vector>

namespace rbcv {

using Rice::detail::protect;

extern Rice::Class rb_eError, rb_cMat, rb_cContour, rb_cRotatedRect;
extern Rice::Module rb_mRbCV;

// Defines everything in generated.cpp.
void init_generated();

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

  // For functions that modify a Mat: OpenCV may have allocated new pixels.
  void replace(cv::Mat&& src) {
    m = std::move(src);
    ssize_t now = m.total() * m.elemSize();
    rb_gc_adjust_memory_usage(now - bytes);
    bytes = now;
  }
};

struct Contour {
  std::vector<cv::Point> points;
};

inline void* release_gvl(void* (*fn)(void*), void* arg) {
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
  protect(&release_gvl, trampoline, static_cast<void*>(&body));
  if (error) std::rethrow_exception(error);
}

// ---- Ruby -> OpenCV: get(value, result) ----

template <typename T>
T convert(VALUE v) { return Rice::detail::From_Ruby<T>().convert(v); }

// Rice does not check the type itself: it crashes on numbers and symbols.
inline Mat& to_mat(VALUE v) {
  if (!Rice::Data_Type<Mat>::is_descendant(v))
    throw Rice::Exception(rb_eTypeError, "expected a RbCV::Mat, got %s", rb_obj_classname(v));
  return convert<Mat&>(v);
}

// Fails on a frozen Mat.
inline Mat& writable(VALUE v) {
  Mat& mat = to_mat(v);
  if (RB_OBJ_FROZEN(v)) protect(rb_error_frozen_object, v);
  return mat;
}

inline bool is_number(VALUE v) { return RB_INTEGER_TYPE_P(v) || RB_FLOAT_TYPE_P(v); }

inline void get(VALUE v, bool& out) {
  if (v != Qtrue && v != Qfalse) throw Rice::Exception(rb_eTypeError, "expected true or false");
  out = v == Qtrue;
}
inline void get(VALUE v, int& out) { out = convert<int>(v); }
inline void get(VALUE v, double& out) { out = convert<double>(v); }
inline void get(VALUE v, float& out) { out = static_cast<float>(convert<double>(v)); }
inline void get(VALUE v, size_t& out) {
  long long n = convert<long long>(v);
  if (n < 0) throw std::invalid_argument("expected a number that is not negative");
  out = static_cast<size_t>(n);
}
template <typename T, std::enable_if_t<std::is_enum_v<T>, int> = 0>
void get(VALUE v, T& out) { out = static_cast<T>(convert<int>(v)); }

inline void get(VALUE v, std::string& out) { out = Rice::String(v).str(); }

// Accepts String and Pathname, rejects NUL bytes.
inline void get_path(VALUE v, std::string& out) {
  VALUE s = protect(rb_get_path, v);
  out.assign(RSTRING_PTR(s), RSTRING_LEN(s));
  RB_GC_GUARD(s);
}
// The content of a file, as a String.
inline void get_bytes(VALUE v, cv::Mat& out) {
  VALUE s = Rice::String(v).value();
  if (RSTRING_LEN(s) == 0) throw std::invalid_argument("the data is empty");
  if (RSTRING_LEN(s) > INT_MAX) throw std::invalid_argument("the data is too large");
  out = cv::Mat(1, static_cast<int>(RSTRING_LEN(s)), CV_8UC1, RSTRING_PTR(s)).clone();
  RB_GC_GUARD(s);
}

// Reads exactly N numbers from an Array.
template <typename T, size_t N>
void get_numbers(VALUE v, const char* form, T (&out)[N]) {
  if (!RB_TYPE_P(v, T_ARRAY)) throw Rice::Exception(rb_eTypeError, "expected %s", form);
  Rice::Array a(v);
  if (a.size() != static_cast<long>(N)) throw std::invalid_argument(std::string("expected ") + form);
  for (size_t i = 0; i < N; ++i) get(a[i].value(), out[i]);
}
template <typename T>
void get(VALUE v, cv::Point_<T>& out) {
  T n[2];
  get_numbers(v, "a point: [x, y]", n);
  out = {n[0], n[1]};
}
template <typename T>
void get(VALUE v, cv::Size_<T>& out) {
  T n[2];
  get_numbers(v, "a size: [width, height]", n);
  out = {n[0], n[1]};
}
template <typename T>
void get(VALUE v, cv::Rect_<T>& out) {
  T n[4];
  get_numbers(v, "a rectangle: [x, y, width, height]", n);
  out = {n[0], n[1], n[2], n[3]};
}
// 128 or [b, g, r] or [b, g, r, a]
inline void get(VALUE v, cv::Scalar& out) {
  out = cv::Scalar();
  if (!RB_TYPE_P(v, T_ARRAY)) return get(v, out[0]);
  Rice::Array a(v);
  if (a.size() < 1 || a.size() > 4) throw std::invalid_argument("a color must have 1 to 4 values");
  for (long i = 0; i < a.size(); ++i) get(a[i].value(), out[static_cast<int>(i)]);
}
inline void get(VALUE v, cv::TermCriteria& out) {
  Rice::Array a(v);
  if (a.size() != 3) throw std::invalid_argument("expected criteria: [type, max_count, epsilon]");
  get(a[0].value(), out.type);
  get(a[1].value(), out.maxCount);
  get(a[2].value(), out.epsilon);
}
// 0...3, 0..2 or 2..
inline void get(VALUE v, cv::Range& out) {
  VALUE first, last;
  int exclusive;
  if (!protect(rb_range_values, v, &first, &last, &exclusive)) throw Rice::Exception(rb_eTypeError, "expected a Range");
  out.start = NIL_P(first) ? 0 : convert<int>(first);
  out.end = NIL_P(last) ? INT_MAX : convert<int>(last);
  if (!NIL_P(last) && !exclusive && out.end < INT_MAX) ++out.end;
}
inline void get(VALUE v, cv::RotatedRect& out) {
  if (!RTEST(protect(rb_obj_is_kind_of, v, rb_cRotatedRect.value())))
    throw Rice::Exception(rb_eTypeError, "expected a RbCV::RotatedRect");
  Rice::Object o(v);
  get(o.call("center").value(), out.center);
  get(o.call("size").value(), out.size);
  get(o.call("angle").value(), out.angle);
}

inline void get(VALUE v, cv::Mat& out);

template <typename T>
void get(VALUE v, std::vector<T>& out) {
  Rice::Array a(v);
  out.clear();
  for (long i = 0; i < a.size(); ++i) {
    T item;
    get(a[i].value(), item);
    out.push_back(std::move(item));
  }
}

// A Mat, a Contour, points as [[x, y], ...] of Integers, or a color or number
// (as in `image.add(10)`). nil means "none".
inline void get(VALUE v, cv::Mat& out) {
  if (NIL_P(v)) {
    out = cv::Mat();
  } else if (is_number(v)) {
    out = cv::Mat(1, 1, CV_64F, cv::Scalar(convert<double>(v)));
  } else if (Rice::Data_Type<Contour>::is_descendant(v)) {
    const auto& points = convert<Contour&>(v).points;
    out = points.empty() ? cv::Mat(0, 1, CV_32SC2) : cv::Mat(points, true);
  } else if (RB_TYPE_P(v, T_ARRAY)) {
    if (RARRAY_LEN(v) > 0 && is_number(rb_ary_entry(v, 0))) {
      std::vector<double> numbers;
      get(v, numbers);
      out = cv::Mat(numbers, true);
    } else {
      std::vector<cv::Point> points;
      Rice::Array a(v);
      for (long i = 0; i < a.size(); ++i) {
        Rice::Array point(a[i].value());
        for (long j = 0; j < point.size(); ++j)
          if (!RB_INTEGER_TYPE_P(point[j].value()))
            throw std::invalid_argument("points in an Array must be Integers; use Mat.from_array for other types");
        points.emplace_back();
        get(point.value(), points.back());
      }
      out = points.empty() ? cv::Mat(0, 1, CV_32SC2) : cv::Mat(points, true);
    }
  } else {
    out = to_mat(v).m;
  }
}

// A Mat that the function modifies. nil starts from an empty Mat.
struct InOut {
  VALUE object = Qnil;
  cv::Mat m;
};
inline void get(VALUE v, InOut& out) {
  out.object = v;
  if (!NIL_P(v)) out.m = writable(v).m;
}
// Mats whose pixels the function modifies.
struct InOutList {
  VALUE object = Qnil;
  std::vector<cv::Mat> mats;
};
inline void get(VALUE v, InOutList& out) {
  Rice::Array a(v);
  out.object = v;
  for (long i = 0; i < a.size(); ++i) out.mats.push_back(writable(a[i].value()).m);
}

// ---- OpenCV -> Ruby: put(value) ----

inline VALUE put(bool v) { return v ? Qtrue : Qfalse; }
template <typename T, std::enable_if_t<(std::is_arithmetic_v<T> || std::is_enum_v<T>) && !std::is_same_v<T, bool>, int> = 0>
VALUE put(T v) {
  if constexpr (std::is_enum_v<T>) return protect(rb_ll2inum, static_cast<long long>(v));
  else if constexpr (std::is_floating_point_v<T>) return protect(rb_float_new, static_cast<double>(v));
  else if constexpr (std::is_unsigned_v<T>) return protect(rb_ull2inum, static_cast<unsigned long long>(v));
  else return protect(rb_ll2inum, static_cast<long long>(v));
}
inline VALUE put(const std::string& s) {
  return protect(rb_utf8_str_new, s.data(), static_cast<long>(s.size()));
}
inline VALUE put(std::vector<uchar>&& data) {
  return protect(rb_str_new, reinterpret_cast<const char*>(data.data()), static_cast<long>(data.size()));
}
inline VALUE put(cv::Mat&& m) {
  // Never share pixels with another Mat, such as the one it was made from.
  if (!m.empty() && (!m.u || m.u->refcount > 1)) m = m.clone();
  return Rice::detail::To_Ruby<Mat>().convert(Mat(std::move(m)));
}
inline VALUE put(Contour&& c) { return Rice::detail::To_Ruby<Contour>().convert(std::move(c)); }

inline VALUE put_list(std::initializer_list<VALUE> values) {
  Rice::Array a;
  for (VALUE v : values) a.push(Rice::Object(v));
  return a.value();
}
template <typename T>
VALUE put(const cv::Point_<T>& p) { return put_list({put(p.x), put(p.y)}); }
template <typename T>
VALUE put(const cv::Size_<T>& s) { return put_list({put(s.width), put(s.height)}); }
template <typename T>
VALUE put(const cv::Rect_<T>& r) { return put_list({put(r.x), put(r.y), put(r.width), put(r.height)}); }
template <typename T, int N>
VALUE put(const cv::Vec<T, N>& v) {
  Rice::Array a;
  for (int i = 0; i < N; ++i) a.push(Rice::Object(put(v[i])));
  return a.value();
}
inline VALUE put(const cv::Scalar& s) { return put(static_cast<const cv::Vec4d&>(s)); }
inline VALUE put(const cv::RotatedRect& r) {
  return rb_cRotatedRect.call("new", Rice::Object(put(r.center)), Rice::Object(put(r.size)),
                              Rice::Object(put(r.angle))).value();
}
template <typename T>
VALUE put(std::vector<T>&& items) {
  Rice::Array a;
  for (auto& item : items) a.push(Rice::Object(put(std::move(item))));
  return a.value();
}
inline VALUE put(InOut& v) {
  if (NIL_P(v.object)) return put(std::move(v.m));
  Mat& mat = to_mat(v.object);
  if (v.m.data != mat.m.data || v.m.size != mat.m.size || v.m.type() != mat.m.type()) mat.replace(std::move(v.m));
  return v.object;
}
inline VALUE put(InOutList& v) { return v.object; }

// Points with Integer coordinates become a Contour, anything else stays a Mat.
inline VALUE put_points(cv::Mat&& m) {
  if (m.type() != CV_32SC2) return put(std::move(m));
  return put(Contour{std::vector<cv::Point>(m.begin<cv::Point>(), m.end<cv::Point>())});
}
inline VALUE put_points(std::vector<cv::Mat>&& mats) {
  Rice::Array a;
  for (auto& m : mats) a.push(Rice::Object(put_points(std::move(m))));
  return a.value();
}

// ---- Calls ----

// Reads the arguments of one call. Every argument can be given by position or by keyword.
class Args {
 public:
  Args(int argc, const VALUE* argv, VALUE self) : self_(self), argv_(argv), given_(argc) {
    if (rb_keyword_given_p()) {
      --given_;
      keywords_ = argv[given_];
    }
  }

  template <typename T>
  void receiver(T& out) { get(self_, out); }

  template <typename T>
  void required(const char* name, T& out) { get(need(name), out); }
  void required_path(const char* name, std::string& out) { get_path(need(name), out); }
  void required_bytes(const char* name, cv::Mat& out) { get_bytes(need(name), out); }

  // Keeps the default in out when the argument is omitted or nil.
  template <typename T>
  void optional(const char* name, T& out) {
    VALUE v = take(name);
    if (v != Qundef && !NIL_P(v)) get(v, out);
  }

  // Call after reading all arguments: rejects the ones that were not read.
  void done() {
    if (given_ > read_)
      throw std::invalid_argument("wrong number of arguments (given " + std::to_string(given_) + ", expected at most " +
                                  std::to_string(read_) + ")");
    if (keywords_ != Qnil && RHASH_SIZE(keywords_) > keywords_read_) {
      VALUE keys = protect(rb_funcall, keywords_, rb_intern("keys"), 0);
      std::string all = Rice::String(protect(rb_inspect, keys)).str();
      throw std::invalid_argument("unknown keyword in " + all);
    }
    matched_ = true;
  }
  bool matched() const { return matched_; }
  VALUE self() const { return self_; }

 private:
  VALUE take(const char* name) {
    int index = read_++;
    VALUE named = Qundef;
    if (keywords_ != Qnil) named = protect(rb_hash_lookup2, keywords_, ID2SYM(rb_intern(name)), Qundef);
    if (named != Qundef) ++keywords_read_;
    if (index >= given_) return named;
    if (named != Qundef) throw std::invalid_argument(std::string("argument given twice: ") + name);
    return argv_[index];
  }
  VALUE need(const char* name) {
    VALUE v = take(name);
    if (v == Qundef) throw std::invalid_argument(std::string("missing argument: ") + name);
    return v;
  }

  VALUE self_;
  const VALUE* argv_;
  VALUE keywords_ = Qnil;
  int given_;
  int read_ = 0;
  size_t keywords_read_ = 0;
  bool matched_ = false;
};

using Function = VALUE (*)(Args&);

// Calls the first overload that accepts the arguments. If none does, raises the error of the first one.
VALUE dispatch(int argc, const VALUE* argv, VALUE self, const Function* overloads, size_t count);

template <Function... overloads>
VALUE method(int argc, VALUE* argv, VALUE self) {
  static constexpr Function list[] = {overloads...};
  return dispatch(argc, argv, self, list, sizeof...(overloads));
}

inline void check(bool ok, const char* message) {
  if (!ok) throw Rice::Exception(rb_eError, "%s", message);
}
inline void check(bool ok, const char* message, const std::string& path) {
  if (!ok) throw Rice::Exception(rb_eError, "%s: %s", message, path.c_str());
}

}  // namespace rbcv
