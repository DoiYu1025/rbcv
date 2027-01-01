// Shared by rbcv.cpp (written by hand) and the files that bin/generate-bindings writes.
#pragma once
#include <rice/rice.hpp>
#include <ruby/thread.h>
#include <opencv2/core.hpp>
#include <opencv2/dnn.hpp>
#include <opencv2/flann/miniflann.hpp>
#include <opencv2/flann/params.h>
#include <opencv2/videoio.hpp>
#include <algorithm>
#include <cmath>
#include <cstdint>
#include <exception>
#include <initializer_list>
#include <limits>
#include <memory>
#include <stdexcept>
#include <string>
#include <type_traits>
#include <utility>
#include <vector>

namespace rbcv {

using Rice::detail::protect;

extern Rice::Class rb_eError, rb_cMat, rb_cContour, rb_cRotatedRect, rb_cKeyPoint, rb_cDMatch;
extern Rice::Class rb_cPoint, rb_cPoint3, rb_cSize, rb_cRect, rb_cTermCriteria, rb_cDetectedFace;
extern Rice::Class rb_cLineSegment, rb_cConnectedComponent;
extern Rice::Module rb_mRbCV;

// Defines everything in generated.cpp and generated_contrib.cpp.
void init_generated();

// Owns a cv::Mat and reports its pixel memory to Ruby's GC.
// Construct only while holding the GVL.
struct Mat {
  cv::Mat m;
  ssize_t bytes;

  Mat() : bytes(0) {}  // before initialize
  explicit Mat(cv::Mat&& src) : m(std::move(src)), bytes(m.total() * m.elemSize()) { count(bytes); }
  Mat(Mat&& o) noexcept : m(std::move(o.m)), bytes(std::exchange(o.bytes, 0)) {}
  Mat(const Mat&) = delete;
  Mat& operator=(const Mat&) = delete;
  ~Mat() { if (bytes) rb_gc_adjust_memory_usage(-bytes); }

  // For functions that modify a Mat: OpenCV may have allocated new pixels.
  void replace(cv::Mat&& src) {
    m = std::move(src);
    ssize_t now = m.total() * m.elemSize();
    ssize_t more = now - bytes;
    bytes = now;
    count(more);
  }

private:
  static void count(ssize_t more) {
    rb_gc_adjust_memory_usage(more);
    // The call above only counts; Ruby checks the count on its own malloc.
    // Without this, a loop that only makes Mats never triggers GC.
    if (more > 0) ruby_xfree(ruby_xmalloc(1));
  }
};

struct Contour {
  std::vector<cv::Point> points;
};

inline void* release_gvl(void* (*fn)(void*), void* arg) {
  return rb_thread_call_without_gvl(fn, arg, nullptr, nullptr);
}

// ---- Blocks and IO objects that OpenCV calls while the GVL is released ----

// The error of the last callback in this thread. It is raised when OpenCV returns, as it must not jump over OpenCV.
inline thread_local int callback_error = 0;
extern "C" int ruby_thread_has_gvl_p(void);

inline void raise_callback_error() {
  if (int tag = std::exchange(callback_error, 0))
    throw Rice::JumpException(static_cast<Rice::JumpException::ruby_tag_type>(tag));
}

// Runs f, which can use Ruby. Returns false if it raised, now or before in the same call of OpenCV.
template <typename F>
bool with_gvl(F f) {
  if (callback_error || !ruby_native_thread_p()) return false;
  auto body = [&] {
    rb_protect([](VALUE p) -> VALUE {
      return Rice::detail::cpp_protect([&]() -> VALUE {
        (*reinterpret_cast<F*>(p))();
        return Qnil;
      });
    }, reinterpret_cast<VALUE>(&f), &callback_error);
  };
  if (ruby_thread_has_gvl_p()) body();
  else rb_thread_call_with_gvl([](void* p) -> void* {
    (*static_cast<decltype(body)*>(p))();
    return nullptr;
  }, &body);
  return !callback_error;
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
  raise_callback_error();
  if (error) std::rethrow_exception(error);
}

// hold: whether other threads can see what f changes.
template <typename F>
void without_gvl(F f, bool hold) {
  if (hold) f();
  else without_gvl(f);
}

// ---- Classes of OpenCV, such as CLAHE and VideoCapture ----

// True for the classes that bin/generate-bindings binds.
template <typename T>
inline constexpr bool is_bound = false;
template <typename T>
inline VALUE class_of = Qnil;

// A method of Feature2D also gets a SIFT, so objects are stored as the first class they inherit from.
template <typename T>
struct RootOf {
  using type = std::conditional_t<std::is_base_of_v<cv::Algorithm, T>, cv::Algorithm, T>;
};
template <typename T>
using Root = typename RootOf<T>::type;

// OpenCV's objects are not thread-safe, and calls release the GVL. Tells which thread uses an object.
// Guarded by the GVL.
struct Busy {
  VALUE thread = Qnil;
  int calls = 0;                 // a thread can pass the same object twice
  std::shared_ptr<Busy> parent;  // set when objects start to use each other
};
inline std::shared_ptr<Busy> root(std::shared_ptr<Busy>& busy) {
  while (busy->parent) busy = busy->parent;
  return busy;
}

template <typename R>
struct Instance {
  std::shared_ptr<R> object;  // empty until initialize
  std::shared_ptr<Busy> busy = std::make_shared<Busy>();
  std::shared_ptr<cv::FileStorage> storage;  // where a FileNode points into
  VALUE source = Qnil;                       // the IO that a VideoCapture reads
  int state = 0, size = 0;                   // for the checks in checks.hpp
};

template <typename R>
const rb_data_type_t* data_type() {
  static const rb_data_type_t type = {
    "RbCV object",
    {[](void* p) { rb_gc_mark(static_cast<Instance<R>*>(p)->source); },
     [](void* p) { delete static_cast<Instance<R>*>(p); }, nullptr, nullptr, {nullptr}},
    nullptr, nullptr, RUBY_TYPED_FREE_IMMEDIATELY};
  return &type;
}

template <typename R>
VALUE allocate(VALUE klass) {
  return rb_data_typed_object_wrap(klass, new Instance<R>, data_type<R>());
}

template <typename T>
Instance<Root<T>>& instance(VALUE v) {
  if (!rb_typeddata_is_kind_of(v, data_type<Root<T>>()))
    throw Rice::Exception(rb_eTypeError, "expected a %s, got %s", rb_class2name(class_of<T>), rb_obj_classname(v));
  return *static_cast<Instance<Root<T>>*>(RTYPEDDATA_GET_DATA(v));
}

template <typename T>
VALUE initialize(VALUE self, std::shared_ptr<T> object) {
  Instance<Root<T>>& i = instance<T>(self);
  if (i.object) throw Rice::Exception(rb_eTypeError, "already initialized");
  if (!object) throw Rice::Exception(rb_eError, "OpenCV did not create the object");
  i.object = std::move(object);
  return self;
}

// From now on, only one thread at a time can use the two objects.
template <typename A, typename B>
void share(Instance<A>& a, Instance<B>& b) {
  auto from = root(a.busy), to = root(b.busy);
  if (from == to) return;
  if (from->calls) to->thread = from->thread;
  to->calls += from->calls;
  from->parent = to;
}

// owner: the object that keeps using the new one.
template <typename T, typename R = Root<T>>
VALUE wrap(std::shared_ptr<T> object, VALUE klass = class_of<T>, Instance<R>* owner = nullptr) {
  VALUE result = initialize<T>(protect(&allocate<Root<T>>, klass), std::move(object));
  if (owner) share(instance<T>(result), *owner);
  return result;
}

// An object that a call uses. No other thread can use it until the call ends.
template <typename T>
class Ref {
 public:
  Ref() = default;
  // For default values.
  Ref(const cv::Ptr<T>& object) : object_(object) {}
  template <typename U = T, std::enable_if_t<is_bound<U> && std::is_copy_constructible_v<U>, int> = 0>
  Ref(U&& object) : object_(std::make_shared<T>(std::move(object))) {}
  Ref(Ref&& o) noexcept : instance_(std::exchange(o.instance_, nullptr)), object_(o.object_) {}
  ~Ref() { if (instance_) --root(instance_->busy)->calls; }

  void lock(VALUE v) {
    Instance<Root<T>>& i = instance<T>(v);
    if (!i.object) throw Rice::Exception(rb_eTypeError, "uninitialized %s", rb_obj_classname(v));
    if constexpr (std::is_same_v<Root<T>, T>) object_ = i.object;
    else if constexpr (std::is_polymorphic_v<Root<T>>) object_ = std::dynamic_pointer_cast<T>(i.object);
    else if (RTEST(protect(rb_obj_is_kind_of, v, class_of<T>))) object_ = std::static_pointer_cast<T>(i.object);
    if (!object_)
      throw Rice::Exception(rb_eTypeError, "expected a %s, got %s", rb_class2name(class_of<T>), rb_obj_classname(v));
    if (i.storage && !i.storage->isOpened()) throw Rice::Exception(rb_eError, "the file is closed");
    auto busy = root(i.busy);
    VALUE thread = rb_thread_current();
    if (busy->calls && busy->thread != thread)
      throw Rice::Exception(rb_eError, "the object is in use by another thread");
    busy->thread = thread;
    ++busy->calls;
    instance_ = &i;
  }

  T& operator*() const { return *object_; }
  T* operator->() const { return object_.get(); }
  cv::Ptr<T> pointer() const { return cv::Ptr<T>(object_); }
  void replace(std::shared_ptr<T> object) { object_ = std::move(object); }
  int& state() const { return instance_->state; }
  int size() const { return instance_->size; }
  Instance<Root<T>>* holder() const { return instance_; }
  template <typename R>
  void share(Instance<R>& other) const {
    if (instance_) rbcv::share(*instance_, other);
  }
  std::shared_ptr<cv::FileStorage> storage() const {
    if constexpr (std::is_same_v<T, cv::FileStorage>) return object_;
    else return instance_->storage;
  }

 private:
  Instance<Root<T>>* instance_ = nullptr;
  std::shared_ptr<T> object_;
};

// Copies that share their state with the originals, as std::vector cannot hold references.
template <typename T>
std::vector<T> objects(const std::vector<Ref<T>>& refs) {
  std::vector<T> result;
  for (auto& ref : refs) result.push_back(*ref);
  return result;
}

template <typename T>
std::vector<cv::Ptr<T>> pointers(const std::vector<Ref<T>>& refs) {
  std::vector<cv::Ptr<T>> result;
  for (auto& ref : refs) result.push_back(ref.pointer());
  return result;
}

// initialize_copy, for dup and clone
template <typename T>
VALUE copy(VALUE self, VALUE other) {
  return Rice::detail::cpp_protect([&]() -> VALUE {
    Ref<T> source;
    source.lock(other);
    return initialize<T>(self, std::make_shared<T>(*source));
  });
}
inline VALUE no_copy(VALUE self, VALUE) {
  rb_raise(rb_eTypeError, "can't copy %s", rb_obj_classname(self));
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

inline void check_frozen(VALUE v) {
  // Rice cannot take a function that never returns from clang, where that is a part of its type.
  void (*raise)(VALUE) = rb_error_frozen_object;
  if (RB_OBJ_FROZEN(v)) protect(raise, v);
}

// Fails on a frozen Mat.
inline Mat& writable(VALUE v) {
  Mat& mat = to_mat(v);
  check_frozen(v);
  return mat;
}

// The items of an Array, and a new Array. Unlike Rice::Array and Rice::Object, they do not register every item
// with the GC, which takes longer than all of the rest. Keep them on the stack, where the GC finds them.
class Items {
public:
  explicit Items(VALUE v) : v_(RB_TYPE_P(v, T_ARRAY) ? v : Rice::Array(v).value()) {}
  ~Items() { RB_GC_GUARD(v_); }
  long size() const { return RARRAY_LEN(v_); }
  VALUE value() const { return v_; }
  // nil if reading another item made the Array shorter
  VALUE operator[](long i) const { return rb_ary_entry(v_, i); }

private:
  VALUE v_;
};
class List {
public:
  explicit List(size_t capacity = 0) : v_(protect(rb_ary_new_capa, static_cast<long>(capacity))) {}
  ~List() { RB_GC_GUARD(v_); }
  void push(VALUE item) { protect(rb_ary_push, v_, item); }
  template <typename T>
  void push(T) = delete; // a number needs put()
  VALUE value() const { return v_; }

private:
  VALUE v_;
};
inline VALUE member(VALUE v, const char* name) { return protect(rb_funcall, v, rb_intern(name), 0); }

inline void get(VALUE v, Rice::Object& out) { out = Rice::Object(v); }

inline bool is_number(VALUE v) { return RB_INTEGER_TYPE_P(v) || RB_FLOAT_TYPE_P(v); }

inline void get(VALUE v, bool& out) {
  if (v != Qtrue && v != Qfalse) throw Rice::Exception(rb_eTypeError, "expected true or false");
  out = v == Qtrue;
}
// The usual numbers are read without a call that could raise.
inline void get(VALUE v, int& out) {
  long n = RB_FIXNUM_P(v) ? RB_FIX2LONG(v) : LONG_MAX;
  out = n >= INT_MIN && n <= INT_MAX ? static_cast<int>(n) : convert<int>(v);
}
inline void get(VALUE v, double& out) {
  out = RB_FLOAT_TYPE_P(v) ? RFLOAT_VALUE(v) : RB_FIXNUM_P(v) ? static_cast<double>(RB_FIX2LONG(v)) : convert<double>(v);
}
inline void get(VALUE v, float& out) {
  double n;
  get(v, n);
  out = static_cast<float>(n);
}
// Unlike the others, rejects a Float.
inline void get(VALUE v, int64_t& out) {
  if (!RB_INTEGER_TYPE_P(v)) throw Rice::Exception(rb_eTypeError, "expected an Integer");
  out = convert<long long>(v);
}
inline void get(VALUE v, uchar& out) {
  int n = convert<int>(v);
  if (n < 0 || n > 255) throw std::invalid_argument("expected a number from 0 to 255");
  out = static_cast<uchar>(n);
}
inline void get(VALUE v, size_t& out) {
  long long n = convert<long long>(v);
  if (n < 0) throw std::invalid_argument("expected a number that is not negative");
  out = static_cast<size_t>(n);
}
template <typename T, std::enable_if_t<std::is_enum_v<T>, int> = 0>
void get(VALUE v, T& out) { out = static_cast<T>(convert<int>(v)); }

// The constants of OpenCV that an argument takes, and the symbols for them: :bgr2gray for COLOR_BGR2GRAY.
struct Symbols {
  bool flags;  // whether they can be combined, as in [:binary, :otsu]
  std::vector<std::pair<const char*, long long>> values;
  // Raises for an unknown name.
  long long operator[](const std::string& name) const;
};
inline std::string symbol_name(VALUE v) { return Rice::String(protect(rb_sym2str, v)).str(); }
// The value of an IMWRITE_* setting and similar ones: a number, true, false, or the rest of the name of a constant.
// {png_strategy: :filtered} is IMWRITE_PNG_STRATEGY, IMWRITE_PNG_STRATEGY_FILTERED.
void get_settings(VALUE hash, std::vector<int>& out, const Symbols& symbols);

template <typename T>
void get(VALUE v, T& out, const Symbols& symbols) {
  if (RB_SYMBOL_P(v)) {
    out = static_cast<T>(symbols[symbol_name(v)]);
  } else if (symbols.flags && RB_TYPE_P(v, T_ARRAY)) {
    long long sum = 0;
    for (long i = 0; i < RARRAY_LEN(v); ++i) {
      VALUE item = rb_ary_entry(v, i);
      int n;
      if (RB_SYMBOL_P(item)) sum |= symbols[symbol_name(item)];
      else get(item, n), sum |= n;
    }
    out = static_cast<T>(sum);
  } else {
    get(v, out);
  }
}
inline void get(VALUE v, std::vector<int>& out, const Symbols& symbols) {
  if (RB_TYPE_P(v, T_HASH)) return get_settings(v, out, symbols);
  Items a(v);
  out.assign(a.size(), 0);
  for (long i = 0; i < a.size(); ++i) get(a[i], out[i], symbols);
}

inline void get(VALUE v, std::string& out) { out = Rice::String(v).str(); }
// One character, or true or false in a mask.
inline void get(VALUE v, char& out) {
  if (v == Qtrue || v == Qfalse) {
    out = v == Qtrue;
    return;
  }
  std::string s;
  get(v, s);
  if (s.size() != 1) throw std::invalid_argument("expected one ASCII character");
  out = s[0];
}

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

// The content of a file that OpenCV takes as a vector.
inline void get(VALUE v, std::vector<uchar>& out) {
  VALUE s = Rice::String(v).value();
  out.assign(RSTRING_PTR(s), RSTRING_PTR(s) + RSTRING_LEN(s));
  RB_GC_GUARD(s);
}

inline bool is_a(VALUE v, const Rice::Class& klass) { return RTEST(rb_obj_is_kind_of(v, klass.value())); }
// The Array for an object of klass, such as a Point. Anything else stays as it is.
inline VALUE array_of(VALUE v, const Rice::Class& klass) {
  return !RB_TYPE_P(v, T_ARRAY) && is_a(v, klass) ? protect(rb_funcall, v, rb_intern("to_a"), 0) : v;
}
// Reads exactly N numbers from an Array, or from an object of klass.
template <typename T, size_t N>
void get_numbers(VALUE v, const Rice::Class& klass, const char* form, T (&out)[N]) {
  v = array_of(v, klass);
  if (!RB_TYPE_P(v, T_ARRAY)) throw Rice::Exception(rb_eTypeError, "expected %s", form);
  Items a(v);
  if (a.size() != static_cast<long>(N)) throw std::invalid_argument(std::string("expected ") + form);
  for (size_t i = 0; i < N; ++i) get(a[i], out[i]);
}
template <typename T>
void get(VALUE v, cv::Point_<T>& out) {
  T n[2];
  get_numbers(v, rb_cPoint, "a Point or [x, y]", n);
  out = {n[0], n[1]};
}
inline void get(VALUE v, cv::Point3f& out) {
  float n[3];
  get_numbers(v, rb_cPoint3, "a Point3 or [x, y, z]", n);
  out = {n[0], n[1], n[2]};
}
template <typename T, int N>
void get(VALUE v, cv::Vec<T, N>& out) {
  get_numbers(v, N == 2 ? rb_cPoint : rb_cPoint3, N == 2 ? "2 numbers" : N == 3 ? "3 numbers" : "4 numbers", out.val);
}
template <typename T>
void get(VALUE v, cv::Size_<T>& out) {
  T n[2];
  get_numbers(v, rb_cSize, "a Size or [width, height]", n);
  out = {n[0], n[1]};
}
template <typename T>
void get(VALUE v, cv::Rect_<T>& out) {
  T n[4];
  get_numbers(v, rb_cRect, "a Rect or [x, y, width, height]", n);
  // OpenCV adds these without a check, so that a sum which does not fit would count as inside of the image.
  if constexpr (std::is_integral_v<T>) {
    for (int i : {0, 1}) {
      long long end = static_cast<long long>(n[i]) + n[i + 2];
      if (end > std::numeric_limits<T>::max() || end < std::numeric_limits<T>::min())
        throw std::invalid_argument("the rectangle is too large");
    }
  }
  out = {n[0], n[1], n[2], n[3]};
}
// 128 or [b, g, r] or [b, g, r, a]
inline void get(VALUE v, cv::Scalar& out) {
  out = cv::Scalar();
  if (!RB_TYPE_P(v, T_ARRAY)) return get(v, out[0]);
  Items a(v);
  if (a.size() < 1 || a.size() > 4) throw std::invalid_argument("a color must have 1 to 4 values");
  for (long i = 0; i < a.size(); ++i) get(a[i], out[static_cast<int>(i)]);
}
extern const Symbols criteria_types;
inline void get(VALUE v, cv::TermCriteria& out) {
  Items a(v);
  if (a.size() != 3) throw std::invalid_argument("expected criteria: [type, max_count, epsilon]");
  get(a[0], out.type, criteria_types);
  get(a[1], out.maxCount);
  get(a[2], out.epsilon);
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
  get(member(v, "center"), out.center);
  get(member(v, "size"), out.size);
  get(member(v, "angle"), out.angle);
}

inline void get(VALUE v, cv::KeyPoint& out) {
  if (!RTEST(protect(rb_obj_is_kind_of, v, rb_cKeyPoint.value())))
    throw Rice::Exception(rb_eTypeError, "expected a RbCV::KeyPoint");
  get(member(v, "pt"), out.pt);
  get(member(v, "size"), out.size);
  get(member(v, "angle"), out.angle);
  get(member(v, "response"), out.response);
  get(member(v, "octave"), out.octave);
  get(member(v, "class_id"), out.class_id);
}
inline void get(VALUE v, cv::DMatch& out) {
  if (!RTEST(protect(rb_obj_is_kind_of, v, rb_cDMatch.value())))
    throw Rice::Exception(rb_eTypeError, "expected a RbCV::DMatch");
  get(member(v, "query_idx"), out.queryIdx);
  get(member(v, "train_idx"), out.trainIdx);
  get(member(v, "img_idx"), out.imgIdx);
  get(member(v, "distance"), out.distance);
}

template <typename T>
void get(VALUE v, Ref<T>& out) { out.lock(v); }
// Settings such as SimpleBlobDetector::Params are copied.
template <typename T, std::enable_if_t<is_bound<T>, int> = 0>
void get(VALUE v, T& out) {
  Ref<T> source;
  source.lock(v);
  out = *source;
}

// Lets OpenCV read a video from an IO. The VideoCapture keeps the IO alive.
class IOReader : public cv::IStreamReader {
 public:
  explicit IOReader(VALUE io) : io_(io) {}

  void attach(Instance<cv::VideoCapture>& video) {
    video.source = io_;
    busy_ = video.busy;
  }

  long long read(char* buffer, long long size) override {
    long long count = 0;
    call([&] {
      VALUE data = protect(rb_funcall, io_, rb_intern("read"), 1, protect(rb_ll2inum, size));
      if (NIL_P(data)) return;
      Rice::String s(data);
      count = std::min<long long>(size, RSTRING_LEN(s.value()));
      std::copy_n(RSTRING_PTR(s.value()), count, buffer);
    });
    return count;
  }
  long long seek(long long offset, int origin) override {
    long long position = -1;
    call([&] {
      protect(rb_funcall, io_, rb_intern("seek"), 2, protect(rb_ll2inum, offset), INT2FIX(origin));
      position = convert<long long>(protect(rb_funcall, io_, rb_intern("pos"), 0));
    });
    return position;
  }

 private:
  // The IO cannot use the VideoCapture that is reading it.
  template <typename F>
  void call(F f) {
    if (rb_during_gc()) return;
    with_gvl([&] {
      auto busy = root(busy_);
      VALUE thread = std::exchange(busy->thread, Qundef);
      int calls = std::exchange(busy->calls, 1);
      auto restore = [&] { busy->thread = thread; busy->calls = calls; };
      try { f(); } catch (...) { restore(); throw; }
      restore();
    });
  }

  VALUE io_;
  std::shared_ptr<Busy> busy_ = std::make_shared<Busy>();
};
inline void get(VALUE v, cv::Ptr<cv::IStreamReader>& out) {
  for (const char* name : {"read", "seek", "pos"})
    if (!protect(rb_respond_to, v, rb_intern(name)))
      throw Rice::Exception(rb_eTypeError, "expected an IO or a similar object, got %s", rb_obj_classname(v));
  out = cv::makePtr<IOReader>(v);
}

inline void get(VALUE v, cv::Ptr<float>& out) {
  out = cv::makePtr<float>();
  get(v, *out);
}

inline void get(VALUE v, cv::Mat& out);
inline void get(VALUE v, cv::MatShape& out);
inline void get(VALUE v, cv::UMat& out);

template <typename T>
void get(VALUE v, std::vector<T>& out);
// A Contour, or points as [[x, y], ...].
inline void get(VALUE v, std::vector<cv::Point>& out) {
  if (Rice::Data_Type<Contour>::is_descendant(v)) out = convert<Contour&>(v).points;
  else get<cv::Point>(v, out);
}
template <typename T>
void get(VALUE v, std::vector<T>& out) {
  Items a(v);
  out.clear();
  for (long i = 0; i < a.size(); ++i) {
    T item;
    get(a[i], item);
    out.push_back(std::move(item));
  }
}

// Points with 2 or 3 numbers. Only Integers become CV_32S, as drawing needs, and anything else CV_32F.
inline cv::Mat points_of(const Items& a) {
  if (a.size() == 0) return cv::Mat(0, 1, CV_32SC2);
  if (a.size() > INT_MAX) throw std::invalid_argument("there are too many points");
  long count = 0;
  bool whole = true;
  std::vector<double> numbers;
  for (long i = 0; i < a.size(); ++i) {
    Items point(array_of(array_of(a[i], rb_cPoint), rb_cPoint3));
    if (i == 0) count = point.size();
    if ((count != 2 && count != 3) || point.size() != count)
      throw std::invalid_argument("expected points as [[x, y], ...] or [[x, y, z], ...]; use Mat.from_array for other lists");
    for (long j = 0; j < count; ++j) {
      VALUE number = point[j];
      if (RB_INTEGER_TYPE_P(number)) {
        int n;
        get(number, n);  // fails for one that is too large
        numbers.push_back(n);
      } else {
        whole = false;
        numbers.emplace_back();
        get(number, numbers.back());
      }
    }
  }
  cv::Mat result;
  cv::Mat(numbers).reshape(static_cast<int>(count), static_cast<int>(a.size())).convertTo(result, whole ? CV_32S : CV_32F);
  return result;
}

// A Mat, a Contour, points as [[x, y], ...], or a color or number (as in `image.add(10)`). nil means "none".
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
      out = points_of(Items(v));
    }
  } else {
    out = to_mat(v).m;
  }
}
// For functions that only take points with Floats.
inline void get_points(VALUE v, cv::Mat& out) {
  get(v, out);
  if (!Rice::Data_Type<Mat>::is_descendant(v) && out.depth() == CV_32S) out.convertTo(out, CV_32F);
}
// For functions that draw.
inline void get_pixels(VALUE v, cv::Mat& out) {
  get(v, out);
  if (!RB_TYPE_P(v, T_ARRAY)) return;
  if (out.type() == CV_32FC2) throw std::invalid_argument("the points must be Integers; Point#round rounds them");
  if (out.type() != CV_32SC2) throw std::invalid_argument("expected points as [[x, y], ...]");
}
// [[1, 0], [0, 1]] is a matrix, and [1, 2] a column.
inline void get_matrix(VALUE v, cv::Mat& out) {
  if (!RB_TYPE_P(v, T_ARRAY) || RARRAY_LEN(v) == 0 || is_number(rb_ary_entry(v, 0))) return get(v, out);
  Items rows(v);
  std::vector<std::vector<double>> numbers;
  get(v, numbers);
  size_t width = numbers[0].size();
  if (width == 0 || width > INT_MAX / 8 || numbers.size() > INT_MAX / 8) throw std::invalid_argument("invalid size of the matrix");
  cv::Mat result(static_cast<int>(numbers.size()), static_cast<int>(width), CV_64F);
  for (size_t y = 0; y < numbers.size(); ++y) {
    if (numbers[y].size() != width) throw std::invalid_argument("every row must have the same size");
    std::copy(numbers[y].begin(), numbers[y].end(), result.ptr<double>(static_cast<int>(y)));
  }
  out = result;
}
template <void (*read)(VALUE, cv::Mat&)>
void get_each(VALUE v, std::vector<cv::Mat>& out) {
  Items a(v);
  out.assign(a.size(), cv::Mat());
  for (long i = 0; i < a.size(); ++i) read(a[i], out[i]);
}
inline void get_points(VALUE v, std::vector<cv::Mat>& out) { get_each<get_points>(v, out); }
inline void get_pixels(VALUE v, std::vector<cv::Mat>& out) { get_each<get_pixels>(v, out); }
inline void get_matrix(VALUE v, std::vector<cv::Mat>& out) { get_each<get_matrix>(v, out); }

// An image, or a number or color for all pixels of another one. As a Mat, OpenCV takes a color for an image if the
// other one is as small, and the result can get the type of the number.
struct Operand {
  cv::Mat m;
  size_t numbers = 0;  // 0 for an image
  cv::Scalar color;
  cv::_InputArray of(const cv::Mat& other) const {
    int channels = other.channels();
    // Several numbers and one channel: a row of a matrix. A Scalar has no more than four numbers.
    if (numbers == 0 || channels > 4 || (channels == 1 && numbers > 1)) return m;
    if (numbers != 1 && numbers != 4 && numbers != static_cast<size_t>(channels))
      throw std::invalid_argument("expected a number or a color with " + std::to_string(channels) + " numbers");
    return color;
  }
};
inline void get(VALUE v, Operand& out) {
  get(v, out.m);
  if (is_number(v) || (RB_TYPE_P(v, T_ARRAY) && RARRAY_LEN(v) > 0 && is_number(rb_ary_entry(v, 0)))) {
    out.numbers = out.m.total();
    out.color = cv::Scalar::all(out.m.at<double>(0));
    if (out.numbers > 1)
      for (int i = 0; i < 4; ++i) out.color[i] = i < static_cast<int>(out.numbers) ? out.m.at<double>(i) : 0;
  }
}

template <typename T, int N, std::enable_if_t<(N > 1), int> = 0>
void get(VALUE v, cv::Matx<T, N, N>& out) {
  cv::Mat m;
  get(v, m);
  if (m.dims != 2 || m.size() != cv::Size(N, N) || m.channels() != 1)
    throw std::invalid_argument("expected a " + std::to_string(N) + "x" + std::to_string(N) + " matrix");
  m.convertTo(cv::Mat(N, N, cv::DataType<T>::type, out.val), cv::DataType<T>::type);
}

// The faces of FaceDetectorYN: one row for each of them, with a rectangle, five points and a score.
struct Faces : cv::Mat {
  using cv::Mat::Mat;
};
// One of these rows.
struct Face : cv::Mat {};
inline void get(VALUE v, Face& out) {
  if (is_a(v, rb_cDetectedFace)) {
    std::vector<float> numbers;
    get(protect(rb_funcall, v, rb_intern("to_a"), 0), numbers);
    cv::Mat(numbers, true).reshape(1, 1).copyTo(out);
  } else {
    get(v, static_cast<cv::Mat&>(out));
  }
  // OpenCV reads the points without a check.
  if (out.dims != 2 || out.type() != CV_32FC1 || out.rows < 1 || out.cols < 14)
    throw std::invalid_argument("expected a RbCV::DetectedFace");
}

// Lines with two ends: one row of four numbers for each of them.
struct LineSegments : cv::Mat {
  using cv::Mat::Mat;
};
// Takes LineSegments, or objects that have one, as LineSegmentDetector finds them.
inline void get(VALUE v, LineSegments& out) {
  if (!RB_TYPE_P(v, T_ARRAY)) return get(v, static_cast<cv::Mat&>(out));
  std::vector<cv::Vec4f> lines;
  Items a(v);
  for (long i = 0; i < a.size(); ++i) {
    VALUE line = a[i];
    if (!is_a(line, rb_cLineSegment) && protect(rb_respond_to, line, rb_intern("line")))
      line = protect(rb_funcall, line, rb_intern("line"), 0);
    if (!is_a(line, rb_cLineSegment)) throw Rice::Exception(rb_eTypeError, "expected RbCV::LineSegment objects");
    cv::Point2f pt1, pt2;
    get(protect(rb_funcall, line, rb_intern("pt1"), 0), pt1);
    get(protect(rb_funcall, line, rb_intern("pt2"), 0), pt2);
    lines.emplace_back(pt1.x, pt1.y, pt2.x, pt2.y);
  }
  if (lines.empty()) out.create(0, 1, CV_32FC4);
  else cv::Mat(lines).copyTo(out);
}

inline void get(VALUE v, cv::UMat& out) {
  cv::Mat m;
  get(v, m);
  m.copyTo(out);
}

// The settings of a FLANN index or of a search in one, as a Hash. OpenCV cannot copy them.
template <typename T>
struct FlannParams {
  cv::Ptr<T> object = cv::makePtr<T>();
  FlannParams() = default;
  template <typename U>
  FlannParams(const cv::Ptr<U>& p) : object(p) {}
  operator const T&() const { return *object; }
  operator const cv::Ptr<T>&() const { return object; }
};
// Checks the names and the values, because FLANN ignores unknown names and crashes with many values.
void set_flann_param(cv::flann::IndexParams& params, const std::string& name, VALUE value);
template <typename T>
void get(VALUE v, FlannParams<T>& out) {
  if (!RB_TYPE_P(v, T_HASH)) throw Rice::Exception(rb_eTypeError, "expected a Hash");
  if (std::is_same_v<T, cv::flann::IndexParams>) static_cast<cvflann::IndexParams*>(out.object->params)->clear();
  Items pairs(protect(rb_funcall, v, rb_intern("to_a"), 0));
  for (long i = 0; i < pairs.size(); ++i) {
    Items pair(pairs[i]);
    set_flann_param(*out.object, Rice::String(protect(rb_obj_as_string, pair[0])).str(), pair[1]);
  }
}

// The sizes of all dimensions.
// A list of Mats, or a Mat with one element in each row.
struct MatRows : std::vector<cv::Mat> {};
inline void get(VALUE v, MatRows& out) {
  if (RB_TYPE_P(v, T_ARRAY)) return get(v, static_cast<std::vector<cv::Mat>&>(out));
  cv::Mat points;
  get(v, points);
  if (points.dims > 2 || points.rows > 0 && !points.isContinuous()) throw std::invalid_argument("points must be a list");
  if (points.cols > 1) points = points.reshape(0, static_cast<int>(points.total()));
  for (int i = 0; i < points.rows; ++i) out.push_back(points.row(i));
}

inline void get(VALUE v, cv::MatShape& out) {
  std::vector<int> sizes;
  get(v, sizes);
  if (sizes.size() > cv::MatShape::MAX_DIMS) throw std::invalid_argument("too many dimensions");
  out = cv::MatShape(sizes);
}

// A value in the settings of a layer.
inline cv::dnn::DictValue dict_value(VALUE v) {
  if (v == Qtrue || v == Qfalse) return cv::dnn::DictValue(v == Qtrue);
  if (RB_INTEGER_TYPE_P(v)) return cv::dnn::DictValue(static_cast<int64_t>(convert<long long>(v)));
  if (RB_FLOAT_TYPE_P(v)) return cv::dnn::DictValue(convert<double>(v));
  if (!RB_TYPE_P(v, T_ARRAY)) return cv::dnn::DictValue(Rice::String(v).str());
  Items a(v);
  if (a.size() == 0) throw std::invalid_argument("a setting is an empty Array");
  auto list = [&](auto item) {
    std::vector<decltype(item)> items;
    get(v, items);
    return items;
  };
  if (RB_TYPE_P(a[0], T_STRING)) {
    auto items = list(std::string());
    return cv::dnn::DictValue::arrayString(items.begin(), static_cast<int>(items.size()));
  }
  for (long i = 0; i < a.size(); ++i)
    if (!RB_INTEGER_TYPE_P(a[i])) {
      auto items = list(double());
      return cv::dnn::DictValue::arrayReal(items.begin(), static_cast<int>(items.size()));
    }
  auto items = list(int64_t());
  return cv::dnn::DictValue::arrayInt(items.begin(), static_cast<int>(items.size()));
}

// The settings of a layer. blobs: its weights, as Mats.
inline void get(VALUE v, cv::dnn::LayerParams& out) {
  if (!RB_TYPE_P(v, T_HASH)) throw Rice::Exception(rb_eTypeError, "expected a Hash");
  Items pairs(protect(rb_funcall, v, rb_intern("to_a"), 0));
  for (long i = 0; i < pairs.size(); ++i) {
    Items pair(pairs[i]);
    std::string name = Rice::String(protect(rb_obj_as_string, pair[0])).str();
    if (name == "blobs") {
      get(pair[1], out.blobs);
      for (auto& blob : out.blobs) blob = blob.clone();
    } else {
      out.set(name, dict_value(pair[1]));
    }
  }
}

// OpenCV may write into these. Leaves the pixels of the caller alone.
inline void detach(cv::Mat& m) { m = m.clone(); }
inline void detach(std::vector<cv::Mat>& mats) { for (auto& m : mats) detach(m); }

// A Mat that the function modifies. nil starts from an empty Mat.
struct InOut {
  VALUE object = Qnil;
  cv::Mat m;
};
inline void get(VALUE v, InOut& out) {
  out.object = v;
  if (!NIL_P(v)) out.m = writable(v).m;
}
// An Array or a Contour becomes a new Mat.
template <typename Get>
void get_as(VALUE v, InOut& out, Get read) {
  if (!RB_TYPE_P(v, T_ARRAY) && !Rice::Data_Type<Contour>::is_descendant(v)) return get(v, out);
  read(v, out.m);
}
inline void get_points(VALUE v, InOut& out) {
  get_as(v, out, [](VALUE points, cv::Mat& m) { get_points(points, m); });
}
inline void get_matrix(VALUE v, InOut& out) {
  get_as(v, out, [](VALUE rows, cv::Mat& m) { get_matrix(rows, m); });
}
// Mats whose pixels the function modifies.
struct InOutList {
  VALUE object = Qnil;
  std::vector<cv::Mat> mats;
};
inline void get(VALUE v, InOutList& out) {
  Items a(v);
  out.object = v;
  for (long i = 0; i < a.size(); ++i) out.mats.push_back(writable(a[i]).m);
}

// ---- OpenCV -> Ruby: put(value) ----

inline VALUE put(bool v) { return v ? Qtrue : Qfalse; }
template <typename T, std::enable_if_t<(std::is_arithmetic_v<T> || std::is_enum_v<T>) && !std::is_same_v<T, bool>, int> = 0>
VALUE put(T v) {
  if constexpr (std::is_enum_v<T>) return protect(rb_ll2inum, static_cast<long long>(v));
  else if constexpr (std::is_floating_point_v<T>) return protect(rb_float_new, static_cast<double>(v));
  else if constexpr (std::is_unsigned_v<T>) return protect(rb_ull2inum, static_cast<unsigned long long>(v));
  else if (RB_FIXABLE(static_cast<long long>(v))) return RB_LONG2FIX(static_cast<long>(v));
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
inline VALUE put(cv::UMat&& m) {
  cv::Mat copy;
  m.copyTo(copy);
  return put(std::move(copy));
}
inline VALUE put(cv::Ptr<float>&& n) { return n ? put(*n) : Qnil; }
inline VALUE put(Contour&& c) { return Rice::detail::To_Ruby<Contour>().convert(std::move(c)); }

inline VALUE put_list(std::initializer_list<VALUE> values) {
  List a;
  for (VALUE v : values) a.push(v);
  return a.value();
}
// Several results of a method, as an object of klass, which define_result made.
inline VALUE put_result(VALUE klass, std::initializer_list<VALUE> values) {
  return protect(rb_funcallv, klass, rb_intern("new"), static_cast<int>(values.size()), values.begin());
}
// The same for lists with one value for each object.
inline VALUE put_rows(VALUE klass, std::initializer_list<VALUE> lists) {
  List result;
  long size = RARRAY_LEN(*lists.begin());
  for (long i = 0; i < size; ++i) {
    VALUE values = protect(rb_ary_new);
    // nil if this method has no such list, or OpenCV left it shorter.
    for (VALUE list : lists) protect(rb_ary_push, values, NIL_P(list) ? Qnil : rb_ary_entry(list, i));
    result.push(protect(rb_apply, klass, rb_intern("new"), values));
  }
  return result.value();
}
// Makes a class with Data.define.
void define_result(VALUE& klass, VALUE owner, const char* name, std::initializer_list<const char*> members);
template <typename Item, typename T>
VALUE put_member(const std::vector<Item>& items, T Item::*member) {
  List a;
  for (const auto& item : items) a.push(put(item.*member));
  return a.value();
}
template <typename T, int N, std::enable_if_t<(N > 1), int> = 0>
VALUE put(const cv::Matx<T, N, N>& m) {
  return put(cv::Mat(m));
}

template <typename T>
VALUE put(const cv::Point_<T>& p) { return put_result(rb_cPoint.value(), {put(p.x), put(p.y)}); }
inline VALUE put(const cv::Point3f& p) { return put_result(rb_cPoint3.value(), {put(p.x), put(p.y), put(p.z)}); }
inline VALUE put(const cv::TermCriteria& c) {
  return put_result(rb_cTermCriteria.value(), {put(c.type), put(c.maxCount), put(c.epsilon)});
}
inline VALUE put(const cv::MatShape& shape) {
  List a;
  for (size_t i = 0; i < shape.size(); ++i) a.push(put(shape[i]));
  return a.value();
}
template <typename T>
VALUE put(const cv::Size_<T>& s) { return put_result(rb_cSize.value(), {put(s.width), put(s.height)}); }
template <typename T>
VALUE put(const cv::Rect_<T>& r) {
  return put_result(rb_cRect.value(), {put(r.x), put(r.y), put(r.width), put(r.height)});
}
template <typename T, int N>
VALUE put(const cv::Vec<T, N>& v) {
  List a;
  for (int i = 0; i < N; ++i) a.push(put(v[i]));
  return a.value();
}
inline VALUE put(const cv::Vec2d& v) { return put(cv::Point2d(v[0], v[1])); }
inline VALUE put(const cv::Vec3f& v) { return put(cv::Point3f(v[0], v[1], v[2])); }
template <typename T>
VALUE put_line(const cv::Point_<T>& pt1, const cv::Point_<T>& pt2) {
  return put_result(rb_cLineSegment.value(), {put(pt1), put(pt2)});
}
inline VALUE put(const cv::Vec4f& v) { return put_line(cv::Point2f(v[0], v[1]), cv::Point2f(v[2], v[3])); }
inline VALUE put(const cv::Vec4i& v) { return put_line(cv::Point(v[0], v[1]), cv::Point(v[2], v[3])); }
// The corners of a triangle.
inline VALUE put(const cv::Vec6f& v) {
  return put_list({put(cv::Point2f(v[0], v[1])), put(cv::Point2f(v[2], v[3])), put(cv::Point2f(v[4], v[5]))});
}
inline VALUE put(const cv::Scalar& s) { return put(static_cast<const cv::Vec4d&>(s)); }
inline VALUE put(const cv::RotatedRect& r) {
  return put_result(rb_cRotatedRect.value(), {put(r.center), put(r.size), put(r.angle)});
}
inline VALUE put(const cv::KeyPoint& k) {
  return put_result(rb_cKeyPoint.value(), {put(k.pt), put(k.size), put(k.angle), put(k.response),
                                                put(k.octave), put(k.class_id)});
}
inline VALUE put(const cv::DMatch& m) {
  return put_result(rb_cDMatch.value(), {put(m.queryIdx), put(m.trainIdx), put(m.imgIdx), put(m.distance)});
}
template <typename T, std::enable_if_t<is_bound<T>, int> = 0>
VALUE put(T&& object) { return wrap<T>(std::make_shared<T>(std::move(object))); }
template <typename T>
VALUE put(cv::Ptr<T>&& object) { return wrap<T>(std::move(object)); }
// The result of a method of a FileStorage or FileNode.
template <typename T>
VALUE put_node(cv::FileNode&& node, const Ref<T>& self) {
  VALUE result = wrap<cv::FileNode>(std::make_shared<cv::FileNode>(std::move(node)));
  instance<cv::FileNode>(result).storage = self.storage();
  return result;
}
// Regions, as outlines or as all of their points.
inline VALUE put(std::vector<std::vector<cv::Point>>&& regions) {
  List a;
  for (auto& points : regions) a.push(put(Contour{std::move(points)}));
  return a.value();
}
template <typename T>
VALUE put(std::vector<T>&& items) {
  List a(items.size());
  for (auto& item : items) a.push(put(std::move(item)));
  return a.value();
}
inline VALUE put(InOut& v) {
  if (NIL_P(v.object)) return put(std::move(v.m));
  Mat& mat = to_mat(v.object);
  if (v.m.data != mat.m.data || v.m.size != mat.m.size || v.m.type() != mat.m.type()) mat.replace(std::move(v.m));
  return v.object;
}
inline VALUE put(InOutList& v) { return v.object; }
inline VALUE put(Faces&& faces) {
  List a;
  for (int i = 0; i < faces.rows; ++i) {
    const float* n = faces.ptr<float>(i);
    a.push(put_result(rb_cDetectedFace.value(), {
      put(cv::Rect(cvRound(n[0]), cvRound(n[1]), cvRound(n[2]), cvRound(n[3]))), put(cv::Point2f(n[4], n[5])),
      put(cv::Point2f(n[6], n[7])), put(cv::Point2f(n[8], n[9])), put(cv::Point2f(n[10], n[11])),
      put(cv::Point2f(n[12], n[13])), put(n[14])}));
  }
  return a.value();
}

// A list with what convert makes from the numbers of each element of m.
template <typename F>
VALUE put_each(const cv::Mat& m, F convert) {
  List a;
  if (m.empty()) return a.value();
  cv::Mat rows;
  m.reshape(1, static_cast<int>(m.total())).convertTo(rows, CV_64F);
  for (int i = 0; i < rows.rows; ++i) a.push(convert(rows.ptr<double>(i)));
  return a.value();
}
// Of the four numbers of a Scalar, those of the channels.
inline int channels_of(const cv::Mat& m) { return m.channels(); }
inline int channels_of(const std::vector<cv::Mat>& mats) { return mats.empty() ? 1 : mats[0].channels(); }
inline VALUE put_channels(const cv::Scalar& s, int channels) {
  List a;
  for (int i = 0; i < std::min(channels, 4); ++i) a.push(put(s[i]));
  return a.value();
}
template <typename T = double>
VALUE put_column(const cv::Mat& m, int column, double divisor = 1) {
  return put_each(m, [=](const double* n) { return put(static_cast<T>(n[column] / divisor)); });
}
// Points, of which x is in this column and y in the next one.
inline VALUE put_points_at(const cv::Mat& m, int column) {
  return put_each(m, [=](const double* n) { return put(cv::Point2d(n[column], n[column + 1])); });
}
inline VALUE put(LineSegments&& lines) {
  bool integers = lines.depth() == CV_32S;
  return put_each(lines, [=](const double* n) {
    return integers ? put(cv::Vec4i(cvRound(n[0]), cvRound(n[1]), cvRound(n[2]), cvRound(n[3])))
                    : put(cv::Vec4f(cv::Vec4d(n[0], n[1], n[2], n[3])));
  });
}
// OpenCV gives half of the lengths of the axes, and RotatedRect has all of them.
inline VALUE put_ellipse(double x, double y, double a, double b, double degrees) {
  return put(cv::RotatedRect(cv::Point2d(x, y), cv::Size2d(2 * a, 2 * b), static_cast<float>(degrees)));
}
// The center, the axes, the score and the angle in radians.
inline VALUE put_found_ellipses(const cv::Mat& m) {
  return put_each(m, [](const double* n) { return put_ellipse(n[0], n[1], n[2], n[3], n[5] * 180 / CV_PI); });
}
// The center, the radius of a circle or 0, and the axes and the angle of an ellipse or 0.
inline VALUE put_drawn_ellipses(const cv::Mat& m) {
  return put_each(m, [](const double* n) { return put_ellipse(n[0], n[1], n[2] + n[3], n[2] + n[4], n[5]); });
}
// The first or the second half of the numbers, as a point in an image or in space.
inline VALUE put_half(const cv::Mat& m, int half) {
  int size = static_cast<int>(m.total()) / 2;
  const float* n = m.ptr<float>() + half * size;
  return size == 3 ? put(cv::Point3f(n[0], n[1], n[2])) : put(cv::Point2f(n[0], n[1]));
}
inline VALUE put_components(const cv::Mat& stats, const cv::Mat& centroids) {
  List a;
  for (int i = 0; i < stats.rows; ++i) {
    const int* n = stats.ptr<int>(i);
    a.push(put_result(rb_cConnectedComponent.value(), {
      put(cv::Rect(n[cv::CC_STAT_LEFT], n[cv::CC_STAT_TOP], n[cv::CC_STAT_WIDTH], n[cv::CC_STAT_HEIGHT])),
      put(n[cv::CC_STAT_AREA]), put(cv::Point2d(centroids.at<double>(i, 0), centroids.at<double>(i, 1)))}));
  }
  return a.value();
}

// Points with Integer coordinates become a Contour, anything else stays a Mat.
inline VALUE put_points(cv::Mat&& m) {
  if (m.type() != CV_32SC2) return put(std::move(m));
  return put(Contour{std::vector<cv::Point>(m.begin<cv::Point>(), m.end<cv::Point>())});
}
inline VALUE put_points(std::vector<cv::Mat>&& mats) {
  List a;
  for (auto& m : mats) a.push(put_points(std::move(m)));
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
  // Before a setter.
  void check_frozen() const {
    rbcv::check_frozen(self_);
  }

  template <typename T>
  void receiver_points(T& out) { get_points(self_, out); }

  // symbols: the names that the argument takes for constants.
  template <typename T, typename... S>
  void required(const char* name, T& out, const S&... symbols) { get(need(name), out, symbols...); }
  void required_path(const char* name, std::string& out) { get_path(need(name), out); }
  void required_bytes(const char* name, cv::Mat& out) { get_bytes(need(name), out); }
  template <typename T>
  void required_points(const char* name, T& out) { get_points(need(name), out); }
  template <typename T>
  void required_pixels(const char* name, T& out) { get_pixels(need(name), out); }
  template <typename T>
  void required_matrix(const char* name, T& out) { get_matrix(need(name), out); }

  // Keeps the default in out when the argument is omitted or nil.
  template <typename T, typename... S>
  void optional(const char* name, T& out, const S&... symbols) {
    if (VALUE v = given(name); !NIL_P(v)) get(v, out, symbols...);
  }
  void optional_path(const char* name, std::string& out) {
    if (VALUE v = given(name); !NIL_P(v)) get_path(v, out);
  }
  template <typename T>
  void optional_points(const char* name, T& out) {
    if (VALUE v = given(name); !NIL_P(v)) get_points(v, out);
  }
  template <typename T>
  void optional_matrix(const char* name, T& out) {
    if (VALUE v = given(name); !NIL_P(v)) get_matrix(v, out);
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
  VALUE given(const char* name) {
    VALUE v = take(name);
    return v == Qundef ? Qnil : v;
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
