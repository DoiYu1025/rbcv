# frozen_string_literal: true

# Calls every method with hostile arguments, to find inputs that crash OpenCV
# instead of raising. Not part of `rake`: run it after changing the extension.
# Usage: bundle exec ruby -Ilib test/fuzz.rb [SECONDS] [PROCESSES]
#        bundle exec ruby -Ilib test/fuzz.rb replay SEED
# FUZZ_SEED=NUMBER makes the same calls every time, as many as there is time for.
# FUZZ_ONLY=REGEXP limits the calls to the methods whose "Class#name" matches.
require "rbcv"
require "tmpdir"
require "fileutils"
require "stringio"
require "timeout"
require_relative "fuzz_signatures"
require_relative "fuzz_usual"
require_relative "fuzz_usual_contrib"

# glibc then aborts when a buffer that was written past its end is freed.
heap_check = "libc_malloc_debug.so.0"
if RUBY_PLATFORM.include?("linux") && !ENV["MALLOC_CHECK_"]
  exec({ "LD_PRELOAD" => heap_check, "MALLOC_CHECK_" => "3" }, RbConfig.ruby, *$LOAD_PATH.first(1).map { |d| "-I#{d}" },
       __FILE__, *ARGV)
end
# macOS aborts a process made with fork when it uses OpenCL.
if RUBY_PLATFORM.include?("darwin") && !ENV["OPENCV_OPENCL_RUNTIME"]
  exec({ "OPENCV_OPENCL_RUNTIME" => "disabled", "OBJC_DISABLE_INITIALIZE_FORK_SAFETY" => "YES" }, RbConfig.ruby,
       *$LOAD_PATH.first(1).map { |d| "-I#{d}" }, __FILE__, *ARGV)
end

# How to make an object of a class: the arguments of new, and calls that change its state.
FuzzObject = Struct.new(:owner, :arguments, :steps) do
  # Called with the class and the name of every method before it runs.
  singleton_class.attr_accessor :before
  self.before = ->(_owner, _name) {}

  def self.build(value)
    case value
    when FuzzObject then value.build
    when Array then value.map { |v| build(v) }
    else value
    end
  end

  def build
    object = FuzzObject.build(first)
    steps.each do |name, arguments|
      arguments = FuzzObject.build(arguments)
      FuzzObject.before.call(object.class, name)
      object.public_send(name, *arguments)
    rescue StandardError, NoMemoryError
      next
    end
    object
  end

  private

  # Some classes have no new.
  def first
    given = FuzzObject.build(arguments)
    case owner
    when "FileNode" then given.first.root
    when "DNN::Net" then FuzzUsual.net
    when "DNN::Layer" then FuzzUsual.prepared_net.layer("Flatten")
    when "Octree" then RbCV::Octree.create_with_resolution(*given)
    when "Detail::Blender", "Detail::SeamFinder", "Detail::ExposureCompensator", "Detail::Timelapser"
      RbCV.const_get(owner).create_default(*given)
    else
      FuzzObject.before.call(RbCV.const_get(owner), :new)
      RbCV.const_get(owner).new(*given)
    end
  end
end

# One call, chosen by a seed so that it can be repeated.
class FuzzCall
  include RbCV

  INTS = [-(2**31), -300, -41, -1, 0, 1, 2, 3, 5, 31, 99, 255, (2**31) - 1].freeze
  FLOATS = [0, 0.5, 1.5, -1, 3, 255, 1e308, Float::NAN, Float::INFINITY].freeze
  HANDWRITTEN = [
    ["Mat", :crop, false, ["int int int int", "Rect"]], ["Mat", :[], false, ["int int"]],
    ["Mat", :[]=, false, ["int int Scalar", "int int double"]], ["Mat", :fill, false, ["Scalar Mat?", "double Mat?"]],
    ["Mat", :convert_to, false, ["int double? double?"]],
    ["RbCV", :create_trackbar, true, ["String String int int"]], ["RbCV", :set_mouse_callback, true, ["String"]],
    ["RbCV", :create_button, true, ["String int? bool?"]], ["Mat", :to_a, false, [""]],
    ["Mat", :to_binary, false, [""]], ["Mat", :points, false, [""]],
    ["Mat", :clone, false, [""]], ["Mat", :==, false, ["Mat"]], ["Mat", :inspect, false, [""]],
    ["FileNode", :children, false, [""]], ["FileNode", :value, false, [""]],
    ["Contour", :eql?, false, ["Mat"]], ["Contour", :hash, false, [""]], ["Contour", :inspect, false, [""]]
  ].freeze
  FILES = "/tmp/rbcv-fuzz" # FuzzUsual uses it too
  DEPTHS = [CV_8UC1, CV_8UC1, CV_8UC1, CV_32FC1, CV_32FC1, CV_64FC1, *(CV_8UC1..CV_32UC1)].freeze
  CHANNEL_STEP = CV_8UC2 - CV_8UC1
  FIXTURES = File.expand_path("fixtures", __dir__)
  YAML_FILE = "%YAML:1.0\n---\nnumber: 1\nreal: 1.5\ntext: abc\nlist: [1, 2, [3, x]]\nmap: {a: 1, b: {c: 2}}\n" \
              "mat: !!opencv-matrix\n   rows: 1\n   cols: 2\n   dt: f\n   data: [1., 2.]\n"
  # They change settings of the whole process, or read files.
  SKIPPED = %i[num_threads= use_optimized= use_opencl= use_ipp= use_ipp_not_exact= set_parallel_for_backend
               find_file find_file_or_keep add_samples_data_search_path add_samples_data_search_sub_directory].freeze
  # Finding many markers that differ enough takes minutes.
  SLOW = %i[extend_dictionary].freeze
  # They wait for a window, or open one.
  WINDOWS = /window|trackbar|mouse_callback|wait_key|poll_key|imshow|select_roi|display_|current_ui|add_text\z/
  # They run as many iterations as they are told to.
  ITERATING = Regexp.union(/\AMat#(kmeans|solve_poly|denoise_tvl1|dt_filter|calc_optical_flow_farneback)/,
                           /\AANNIndex#build/, /::(Superpixel\w+|ScanSegment)#/,
                           /\A\w+(OpticalFlow|Refinement|Robertson)#/).freeze
  FUZZ_CLASSES = [*FUZZ_PARENTS.flatten, *FUZZ_SIGNATURES.filter_map { |owner, name| owner if name == :new },
                  "FileNode", "Octree", "DNN::Layer", "Detail::Timelapser", "FontFace"].uniq.freeze
  # OpenCV may lack modules of opencv_contrib.
  BOUND = FUZZ_SIGNATURES.select do |owner, name, class_method|
    next unless RbCV.const_defined?(owner) || owner == "RbCV"

    target = owner == "RbCV" ? RbCV : RbCV.const_get(owner)
    class_method ? target.respond_to?(name) : target.method_defined?(name)
  end.freeze
  ALL = (BOUND + HANDWRITTEN).reject do |owner, name|
    SKIPPED.include?(name) || SLOW.include?(name) || owner == "Viz3D" || owner == "DNN::Tokenizer" ||
      (%w[RbCV Mat].include?(owner) && name.match?(WINDOWS) && name != :create_hanning_window)
  end.freeze
  MODIFYING = ALL.select { |_, _, _, overloads| overloads.any?(/InOut/) }.map { |signature| signature[1] }
                 .push(:fill, :[]=).freeze
  ONLY = Regexp.new(ENV.fetch("FUZZ_ONLY", ""))
  SIGNATURES = ALL.select { |owner, name| "#{owner}##{name}".match?(ONLY) }.freeze
  CALLS = FuzzUsual::CALLS + (RbCV::CONTRIB_MODULES.empty? ? [] : FuzzUsual::CONTRIB_CALLS)
  USUAL = CALLS.select { |name, _| SIGNATURES.any? { |_, n| n == name } }.freeze

  attr_reader :name

  def initialize(seed)
    @random = Random.new(seed)
    srand(seed) # for FuzzUsual
    @usual = USUAL.empty? || rand(4).positive? ? nil : pick(USUAL)
    @owner, @name, @class_method, overloads = @usual ? ["Mat", @usual.first, false, [""]] : pick(SIGNATURES)
    @types = pick(overloads).split
    # Half of the calls look like normal use, to get past the first checks.
    @hostile = rand(2).zero?
    @depth = pick(DEPTHS)
    @size = [rand(1..40), rand(1..40)]
    @geometric = rand(2).zero?
    @real = pick([CV_32FC1, CV_64FC1])
  end

  # False when the call changed a Mat that it should only read.
  def run
    prepare
    target = FuzzObject.build(@target)
    arguments = FuzzObject.build(@arguments)
    before = pixels(target, arguments)
    FuzzObject.before.call(target.is_a?(Module) ? target : target.class, @name)
    begin
      result = target.public_send(@name, *arguments)
    rescue StandardError, NoMemoryError
      # Raising is the correct answer to bad arguments.
      result = target
    end
    after = pixels(target, arguments)
    # Methods that draw return self, or where the text ends.
    before == after || ((result.equal?(target) || @name == :put_text) && before.drop(1) == after.drop(1))
  rescue StandardError, NoMemoryError
    true
  ensure
    # Free the buffers now, so that the heap check blames this call.
    @target = @arguments = nil
    GC.start
  end

  def to_s
    prepare
    "#{describe(@target)}.#{@name}(#{@arguments.map { |a| describe(a) }.join(", ")})"
  end

  private

  def pixels(target, arguments)
    return [] if MODIFYING.include?(@name)

    [target, *arguments.flatten].map { |value| value.to_binary if value.is_a?(Mat) }
  end

  def rand(...) = @random.rand(...)
  def pick(list) = list[rand(list.size)]

  def prepare
    return if @target
    return prepare_usual if @usual

    @target = @class_method ? owner_module : receiver
    useful = @name == :new && @owner =~ /Video|FileS/ && rand(2).zero?
    @arguments = useful ? new_arguments(@owner) : given(@types).map { |type| argument(type) }
  end

  # A call that would succeed, but for one or two changes.
  def prepare_usual
    FileUtils.mkdir_p(FILES)
    @target, @arguments = FuzzUsual.instance_exec(&@usual.last)
    return @target = mutate(@target) if @target.is_a?(Mat) && rand(5).zero?

    rand(1..2).times do
      index = rand(@arguments.size + 1)
      @arguments[index] = mutate(@arguments[index]) if index < @arguments.size
    end
  end

  def mutate(value)
    case value
    when Integer then @name == :xphoto_inpaint ? int : pick([int, value + pick([-1, 1]), 0])
    when Float then float
    when true, false then !value
    when nil then pick([mat, matrix, noise(@depth)])
    when Mat then mutate_mat(value)
    when Array then mutate_list(value)
    when Hash then value.transform_values { |v| rand(2).zero? ? v : mutate(v) }
    else value
    end
  end

  def mutate_list(list)
    return [] if list.empty? || rand(5).zero?

    index = rand(list.size)
    case rand(3)
    when 0 then list.dup.tap { |l| l.delete_at(index) }
    when 1 then list + [list[index]]
    else list.dup.tap { |l| l[index] = mutate(l[index]) }
    end
  end

  def mutate_mat(value)
    case rand(8)
    when 0 then mat
    when 1 then matrix
    when 2 then Mat.new(0, 0, value.type)
    when 3 then value.reshape(1)
    when 4 then value.resize([rand(1..40), rand(1..40)])
    when 5 then value.crop(0, 0, rand(1..value.cols), rand(1..value.rows))
    when 6 then value.multiply(pick([0.0, -1.0, 1e30, Float::NAN]))
    else value.add(0, nil, pick(DEPTHS))
    end
  rescue RbCV::Error
    value.transpose
  end

  def owner_module
    return RbCV if @owner == "RbCV"

    RbCV.const_get(@owner)
  end

  def receiver
    case @owner
    when "Mat" then mat
    when "Contour" then contour
    when "RotatedRect" then rotated_rect
    when "KeyPoint" then key_point
    else object(@owner, rand(0..3))
    end
  end

  def ancestors(owner) = owner ? [owner, *ancestors(FUZZ_PARENTS[owner])] : []
  def signatures(owner, name) = ALL.find { |o, n, _| o == owner && n == name }&.last

  # An object of the class or of a subclass, in some state.
  def object(owner, steps = 0)
    return FuzzObject.new(owner, [object("FileStorage")], []) if owner == "FileNode"

    children = ALL.filter_map { |o, name, _| o if name == :new && ancestors(o).include?(owner) }
    concrete = pick(children.empty? ? [owner] : children)
    methods = ALL.select { |o, _, static| !static && ancestors(concrete).include?(o) }
    steps = Array.new(steps) { pick(methods) }.map do |_, name, _, overloads|
      [name, given(pick(overloads).split).map { |type| argument(type) }]
    end
    FuzzObject.new(concrete, new_arguments(concrete), rand(3).zero? ? steps : setup(concrete) + steps)
  end

  # Calls without which most other methods only raise.
  def setup(owner)
    case owner
    when "ANNIndex" then [[:add_items, [noise(CV_32FC1)]], [:build, [3]]]
    when /GeneralizedHough/ then [[:set_template, [noise(CV_8UC1)]]]
    when /\A[A-Za-z]*Matcher/ then [[:add, [[noise(CV_32FC1)]]], [:train, []]]
    when "DNN::Net" then [[:set_input, [FuzzUsual.image.blob_from_image]]]
    when /DNN.*Model/ then [[:input_size=, [[8, 8]]]]
    when "KalmanFilter" then [[:predict, []]]
    when "Tracker", "TrackerMIL" then [[:init, [noise(CV_8UC1), [1, 1, 5, 5]]]]
    when /Blender|Timelapser/ then [[:prepare, [FuzzUsual::PARTS, FuzzUsual::PART_SIZES]]]
    when "FLANN::Index" then [[:build, [FuzzUsual.descriptors, { algorithm: rand(7) }]]]
    when "Volume" then [[:integrate, [FuzzUsual.depth, FuzzUsual.identity(4)]]]
    when /\ABgSegm.*Subtractor/ then [[:apply, [FuzzUsual.color]]]
    when /\ATracker(KCF|CSRT)\z/ then [[:init, [FuzzUsual.color, [20, 20, 20, 20]]]]
    when /Kinfu::(Large)?Kinfu\z/i then [[:update, [FuzzUsual.depths]]]
    when "XImgProc::EdgeDrawing" then [[:detect_edges, [FuzzUsual.lines]]]
    when "Bioinspired::Retina" then [[:run, [noise(CV_8UC1)]]]
    when "XFeatures2D::BOWKMeansTrainer" then [[:add, [noise(CV_32FC1)]]]
    when "Linemod::Detector" then [[:add_template, [[FuzzUsual.linemod_image], "a", FuzzUsual.linemod_mask]]]
    else []
    end
  end

  def noise(type) = Mat.new(*@size, type).tap { |m| m.randu(0, 255) }

  def new_arguments(owner)
    case owner
    when "VideoCapture" then [File.join(FIXTURES, pick(%w[gray.avi gray.mp4]))]
    when "VideoWriter"
      codec = VideoWriter.fourcc(*pick(%w[MJPG mp4v XVID]).chars)
      [file("video", pick([".avi", ".mp4"])), codec, float, @size.reverse, pick([true, false])]
    when "FileStorage"
      pick([[YAML_FILE, FileStorage::READ | FileStorage::MEMORY],
            [pick([".yml", ".json", ".xml"]), FileStorage::WRITE | FileStorage::MEMORY]])
    when "DescriptorMatcher" then [rand(1..6)]
    when "ANNIndex" then [@size.last, pick([0, 0, 0, 1, 2, 3, 4])]
    when "Subdiv2D" then [[0, 0, 100, 100]]
    when "DNN::Net", "DNN::Layer" then []
    when "Detail::Blender", "Detail::SeamFinder", "Detail::ExposureCompensator", "Detail::Timelapser" then [rand(0..4)]
    when "Octree" then pick([[0.1, FuzzUsual.cloud], [0.1, FuzzUsual.cloud, FuzzUsual.cloud]])
    when /\ADNN::.*Model/ then [object("DNN::Net")]
    when "Volume" then volume_arguments
    when "Bioinspired::Retina", "Bioinspired::TransientAreasSegmentationModule"
      [@size.reverse]
    when /Kinfu::\w*Kinfu\z/i then [FuzzUsual.kinfu_params(RbCV.const_get(owner[/\w+Kinfu|Kinfu/]))]
    when "Aruco::CharucoDetector" then [FuzzUsual.board]
    else
      rand(3).zero? ? [] : given(pick(signatures(owner, :new)).split).map { |type| argument(type) }
    end
  end

  def volume_arguments
    type = pick([VOLUME_TYPE_TSDF, VOLUME_TYPE_HASH_TSDF, VOLUME_TYPE_COLOR_TSDF])
    [type, FuzzUsual.volume_settings(type)]
  end

  # Always the same few files, so that the disk does not fill up.
  def file(name, extension)
    FileUtils.mkdir_p(FILES)
    File.join(FILES, "#{name}#{Process.pid}#{extension}")
  end

  # Leaves out some of the optional arguments.
  def given(types)
    # An optional argument may come before a required one.
    required = (types.rindex { |type| !type.end_with?("?") } || -1) + 1
    types.first(rand(required..types.size)).map { |type| type.delete("?") }
  end

  def argument(type)
    case type
    when "vector_uchar" then pick([Onnx.channel_means, Random.new(rand(99)).bytes(rand(0..200))])
    when /\Avector_(.*)/ then Array.new(rand(0..4)) { argument(Regexp.last_match(1)) }
    when "Mat", "UMat", "Operand" then plain_input || (rand(8).zero? ? nil : any_input(type))
    when "MatRows" then rand(2).zero? ? mat : Array.new(rand(0..4)) { mat }
    when "InOutList" then Array.new(rand(0..4)) { mat }
    when "InOut" then rand(8).zero? ? nil : any_input(type)
    when "bool" then pick([true, false])
    when "int", "size_t", "int64", "int64_t" then int
    when "uchar" then rand(0..255)
    when "char" then pick([*"a".."z"])
    when "cvflann_flann_distance_t" then rand(0..10)
    when "Ptr_flann_IndexParams", "Ptr_flann_SearchParams", "IndexParams", "SearchParams" then flann_params
    when "Ptr_IStreamReader" then stream
    when "float", "double", "Ptr_float" then float
    when "Size", "Size2f" then either(Size, small, small)
    when "Vec2f" then [float, float]
    when "Vec3f", "Vec3d", "Point3f" then either(Point3, float, float, float)
    when "Vec3i" then [small, small, small]
    when "Vec4d" then Array.new(4) { float }
    when "Matx33f" then matrix
    when "Matx44f" then rand(4).zero? ? matrix : Mat.eye(4, 4, CV_32FC1)
    when "Matx44d", "Matx33d" then rand(4).zero? ? matrix : Mat.eye(type[4].to_i, type[4].to_i, CV_64FC1)
    when "MatShape" then rand(3).zero? ? Array.new(rand(0..5)) { int } : [1, 3, 8, 8]
    when "LayerParams" then { num_output: int, kernel_size: small, blobs: Array.new(rand(0..2)) { matrix } }
    when "Rect", "Rect2d", "Rect2f" then either(Rect, near, near, small, small)
    when /\APoint/ then either(Point, *point)
    when "Face" then pick([face, mat])
    when "LineSegments" then pick([Array.new(rand(0..3)) { LineSegment.new([float, near], [near, near]) }, mat])
    when "Scalar" then Array.new(rand(1..4)) { float }
    when "Range" then rand(-2..3)..rand(-2..3)
    when "TermCriteria" then either(TermCriteria, rand(0..3), rand(-1..20), float)
    when "RotatedRect" then rotated_rect
    when "KeyPoint" then key_point
    when "DMatch" then DMatch.new(int, int, int, float)
    when "String", "string", "c_string"
      pick(["number", "list", "map", "mat", "FlannBased", "BruteForce", ".png", ".jpg", ".bmp", ".webp", ".tiff",
            "aあ", "", "%s"])
    when "path" then rand(4).zero? ? file("file", ".yml") : "/nonexistent/#{rand(9)}.png"
    when "bytes" then pick([mat_bytes, Random.new(rand(99)).bytes(rand(0..200))])
    when "Text::ERFilter::Callback" then FuzzUsual.text_classifier(pick([4, 7]))
    when "Text::ERFilter" then Text.create_er_filter_nm1(FuzzUsual.text_classifier(4), rand(1..64))
    when *FUZZ_CLASSES then object(type, rand(0..2))
    else raise NotImplementedError, "no arguments for #{type}"
    end
  end

  # An object, or the Array that works too.
  def either(klass, *numbers) = rand(2).zero? ? numbers : klass.new(*numbers)

  # What the methods of classes mostly want.
  def plain_input
    return if @owner == "Mat" || rand(3).zero?

    noise(case @owner
          when "VideoWriter" then CV_8UC3
          when "ANNIndex", /Matcher/ then CV_32FC1
          else CV_8UC1
          end)
  end

  def any_input(type)
    return rows_of_numbers if rand(6).zero?

    return mat if type == "InOut" || rand(6).positive?

    pick([-> { contour }, -> { Array.new(rand(1..5)) { float } }, -> { float }]).call
  end

  def flann_params
    { algorithm: pick([0, 1, 2, 3, 4, 5, 6, 255]), trees: int, branching: int, iterations: int, leaf_size: int,
      eps: float, centers_init: rand(-1..4), cb_index: float, target_precision: float, sample_fraction: float,
      checks: int, table_number: rand(0..20), key_size: rand(0..30), multi_probe_level: rand(-1..3),
      sorted: pick([true, false]), filename: file("index", "") }.select do
      rand(3).zero?
    end
  end

  # A video, or a part of one.
  def stream
    data = File.binread(File.join(FIXTURES, pick(%w[gray.avi gray.mp4])))
    StringIO.new(rand(2).zero? ? data : data[0, rand(data.size)])
  end

  def int
    # INPAINT_FSR_BEST takes half a minute for many small holes. INPAINT_FSR_FAST runs the same code.
    return pick([-1, 0, 2, 3]) if @name == :xphoto_inpaint
    return rand(-1..8) unless @hostile && rand(3).zero?

    pick("#{@owner}##{@name}".match?(ITERATING) ? INTS[..-2] : INTS)
  end

  def face = DetectedFace.new(Rect.new(0, 0, 9, 9), *Array.new(5) { Point.new(float, float) }, 1)
  def small = pick(@hostile ? [-1, 0, 1, 2, 3, 5, 7, 31, 50] : [1, 3, 5, 7, 9])
  def float = pick(@hostile ? FLOATS : [0, 0.5, 1, 1.5, 2, 30, 100])
  def near = @hostile ? rand(-300..300) : rand(0..30)
  def point = @hostile && rand(4).zero? ? [pick(INTS), pick(INTS)] : [near, near]
  def contour = Contour.new(Array.new(rand(0..12)) { point })
  def key_point = KeyPoint.new([near, near], float, float, float, rand(-1..3), int)
  def rotated_rect = RotatedRect.new([float, float], [float, float], float)

  def mat_bytes
    Mat.new(rand(1..9), rand(1..9), CV_8UC3).imencode(pick([".png", ".jpg", ".bmp", ".webp", ".tiff"]))
  end

  # Matrices and lists of points, as the geometry functions want them.
  def matrix
    count = @size.first
    rows, cols = pick([[3, 3], [3, 3], [2, 3], [3, 4], [3, 1], [1, 5], [count, 2], [count, 2], [count, 3], [count, 1]])
    Mat.from_array(Array.new(rows) { Array.new(cols) { rand(9).zero? ? float : rand(-9.0..9.0) } }, @real)
  end

  # Arrays that become points or a matrix.
  def rows_of_numbers
    return Array.new(rand(0..6)) { either(Point, near, near) } if rand(3).zero?

    cols = rand(1..4)
    Array.new(rand(1..6)) { Array.new(cols) { rand(2).zero? ? near : float } }
  end

  # Mats of one call mostly share size and depth; many functions need that.
  def mat
    return matrix if @geometric && rand(8).positive?

    smallest = @hostile ? 0 : 1
    rows, cols = rand(3).zero? ? [rand(smallest..40), pick([1, 2, 3, 4, 5, rand(0..40)])] : @size
    depth = rand(4).zero? ? pick(DEPTHS) : @depth
    type = depth + (pick([0, 0, 0, 1, 2, 2, 3, 4]) * CHANNEL_STEP)
    result = Mat.new(rows, cols, type)
    size = result.to_binary.bytesize
    case rand(4)
    when 0 then result
    when 1 then Mat.from_binary(@random.bytes(size), rows, cols, type)
    else result.add(rand(1..3)).tap { |m| m.randu(0, 20) }
    end
  rescue RbCV::Error
    result
  end

  def describe(value)
    case value
    when Mat then "Mat(#{value.shape.join("x")}, type #{value.type})"
    when FuzzObject
      ["#{value.owner}.new(#{value.arguments.map { |a| describe(a) }.join(", ")})",
       *value.steps.map { |name, arguments| "#{name}(#{arguments.map { |a| describe(a) }.join(", ")})" }].join("; ")
    when Contour then "Contour.new(#{value.to_a})"
    when Array then "[#{value.map { |v| describe(v) }.join(", ")}]"
    else value.inspect[0, 200]
    end
  end
end

# Runs calls in a child process, and starts another one after a crash.
class FuzzWorker
  MEMORY = 3 * (2**30)
  # Seconds before a call counts as endless.
  PATIENCE = 5
  # The exit status of a worker after a call that changed its arguments.
  CHANGED = 9

  attr_reader :calls, :failures

  def initialize(log, seed)
    @log = log
    @random = Random.new(seed)
    @calls = 0
    @failures = []
  end

  def run(finish)
    while now < finish
      File.write("#{@log}.seed", "") # restarts the clock of watch
      reader, writer = IO.pipe
      seeds = Random.new(@random.rand(2**40)) # not the same calls again after a crash
      pid = fork { child(finish, writer, seeds) }
      writer.close
      status = watch(pid)
      @calls += reader.read.to_i
      reader.close
      next if status == :ok

      seed, method = File.read("#{@log}.seed").split
      @failures << [seed.to_i, status, stack, method]
    end
  end

  private

  def now = Process.clock_gettime(Process::CLOCK_MONOTONIC)

  def child(finish, writer, seeds)
    $stderr.reopen("#{@log}.err", "w") # OpenCV warnings and crash reports
    $stdout.reopen(File::NULL)
    Process.setrlimit(Process::RLIMIT_AS, MEMORY) if RUBY_PLATFORM.include?("linux") # macOS has no such limit
    Process.setrlimit(Process::RLIMIT_CORE, 0)
    RbCV.num_threads = 1
    FileUtils.mkdir_p(FuzzCall::FILES)
    Dir.chdir(FuzzCall::FILES) # some methods make files with the name that they get
    calls = 0
    seed = 0
    FuzzObject.before = lambda do |owner, name|
      method = "#{owner}##{name}"
      # Do not run into the same failure again.
      raise "known" if @failures.any? { |*, failed| failed == method }

      File.write("#{@log}.seed", "#{seed} #{method}")
    end
    while now < finish
      seed = seeds.rand(2**40)
      File.write("#{@log}.seed", "#{seed} prepare")
      exit!(CHANGED) unless FuzzCall.new(seed).run
      calls += 1
    end
    writer.write(calls)
    writer.close
    exit!(true)
  end

  def watch(pid)
    loop do
      _, status = Process.wait2(pid, Process::WNOHANG)
      return "changed its arguments" if status&.exitstatus == CHANGED
      return status.success? ? :ok : "crashed (#{status.to_s.sub(/pid \d+ /, "")})" if status

      if Time.now - File.mtime("#{@log}.seed") > PATIENCE
        Process.kill(:KILL, pid)
        Process.wait(pid)
        return "did not finish in #{PATIENCE} seconds"
      end
      sleep 0.02
    end
  end

  def stack
    lines = File.foreach("#{@log}.err", encoding: "BINARY")
    functions = lines.filter_map { |line| line[/libopencv\S*\((_Z\w+)/, 1] }.first(2)
    functions.empty? ? (lines.grep(/Error|BUG/).first || lines.to_a.last).to_s.strip : functions.join(" < ")
  end
end

if ARGV[0] == "replay"
  call = FuzzCall.new(Integer(ARGV[1]))
  puts call
  $stdout.flush
  puts "changed its arguments" unless call.run
  exit
end

covered = (FUZZ_SIGNATURES + FuzzCall::HANDWRITTEN).map { |signature| signature.first(2) }
trivial = %i[rows cols width height shape channels type empty? dup size each ==]
missing = [RbCV::Mat, RbCV::Contour].flat_map do |owner|
  names = owner.instance_methods(false) - trivial - (owner == RbCV::Contour ? %i[to_a] : [])
  names.reject { |name| covered.include?([owner.name.delete_prefix("RbCV::"), name]) }
end
abort "Add these methods to HANDWRITTEN in #{__FILE__}: #{missing.join(", ")}" unless missing.empty?

seconds = Integer(ARGV[0] || 25)
finish = Process.clock_gettime(Process::CLOCK_MONOTONIC) + seconds
first_seed = Integer(ENV["FUZZ_SEED"] || Random.new_seed)
workers = Dir.mktmpdir do |dir|
  list = Array.new(Integer(ARGV[1] || 4)) { |i| FuzzWorker.new("#{dir}/#{i}", first_seed + i) }
  list.map { |worker| Thread.new { worker.run(finish) } }.each(&:join)
  list
end
FileUtils.rm_rf(FuzzCall::FILES)
puts "#{workers.sum(&:calls)} calls finished"
failures = workers.flat_map(&:failures).group_by { |_, status, _, method| [method, status] }
failures.sort_by { |key, _| key.map(&:to_s) }.each do |(name, status), list|
  seed, _, stack = list.first
  puts "#{name} #{status} #{list.size} times, replay #{seed}", "  #{FuzzCall.new(seed)}"[0, 400], "  #{stack}"
end
exit failures.empty?
