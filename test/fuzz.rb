# frozen_string_literal: true

# Calls every method with hostile arguments, to find inputs that crash OpenCV
# instead of raising. Not part of `rake`: run it after changing the extension.
# Usage: bundle exec ruby -Ilib test/fuzz.rb [SECONDS] [PROCESSES]
#        bundle exec ruby -Ilib test/fuzz.rb replay SEED
require "rbcv"
require "tmpdir"
require "timeout"
require_relative "fuzz_signatures"

# glibc then aborts when a buffer that was written past its end is freed.
heap_check = "libc_malloc_debug.so.0"
if RUBY_PLATFORM.include?("linux") && !ENV["MALLOC_CHECK_"]
  exec({ "LD_PRELOAD" => heap_check, "MALLOC_CHECK_" => "3" }, RbConfig.ruby, *$LOAD_PATH.first(1).map { |d| "-I#{d}" },
       __FILE__, *ARGV)
end

# One call, chosen by a seed so that it can be repeated.
class FuzzCall
  include RbCV

  INTS = [-(2**31), -300, -41, -1, 0, 1, 2, 3, 5, 31, 99, 255, (2**31) - 1].freeze
  FLOATS = [0, 0.5, 1.5, -1, 3, 255, 1e308, Float::NAN, Float::INFINITY].freeze
  HANDWRITTEN = [
    ["Mat", :crop, false, ["int int int int"]], ["Mat", :[], false, ["int int"]],
    ["Mat", :to_a, false, [""]], ["Mat", :to_binary, false, [""]], ["Mat", :clone, false, [""]]
  ].freeze
  # They change settings of the whole process, or read files.
  SKIPPED = %i[num_threads= use_optimized= use_opencl= use_ipp= use_ipp_not_exact= set_parallel_for_backend
               find_file find_file_or_keep add_samples_data_search_path add_samples_data_search_sub_directory].freeze
  # They run as many iterations as they are told to.
  ITERATING = %i[kmeans solve_poly].freeze
  SIGNATURES = (FUZZ_SIGNATURES + HANDWRITTEN).reject { |_, name| SKIPPED.include?(name) }.freeze

  attr_reader :name

  def initialize(seed)
    @random = Random.new(seed)
    @owner, @name, @class_method, overloads = pick(SIGNATURES)
    @types = pick(overloads).split
    # Half of the calls look like normal use, to get past the first checks.
    @hostile = rand(2).zero?
    @depth = pick(DEPTHS)
    @size = [rand(1..40), rand(1..40)]
    @geometric = rand(2).zero?
    @real = pick([CV_32FC1, CV_64FC1])
  end

  def run
    prepare
    @target.public_send(@name, *@arguments)
  rescue StandardError, NoMemoryError
    # Raising is the correct answer to bad arguments.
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

  DEPTHS = [CV_8UC1, CV_8UC1, CV_8UC1, CV_32FC1, CV_32FC1, CV_64FC1, *(CV_8UC1..CV_32UC1)].freeze
  CHANNEL_STEP = CV_8UC2 - CV_8UC1

  def rand(...) = @random.rand(...)
  def pick(list) = list[rand(list.size)]

  def prepare
    return if @target

    @target = @class_method ? owner_module : receiver
    @arguments = given_types.map { |type| argument(type) }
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
    end
  end

  # Leaves out some of the optional arguments.
  def given_types
    required = @types.count { |type| !type.end_with?("?") }
    @types.first(rand(required..@types.size)).map { |type| type.delete("?") }
  end

  def argument(type)
    case type
    when /\Avector_(.*)/ then Array.new(rand(0..4)) { argument(Regexp.last_match(1)) }
    when "InOutList" then Array.new(rand(0..4)) { mat }
    when "Mat", "InOut" then rand(8).zero? ? nil : any_input(type)
    when "bool" then pick([true, false])
    when "int", "size_t", "AlgorithmHint" then int
    when "float", "double" then float
    when "Size" then [small, small]
    when "Rect", "Rect2d" then [near, near, small, small]
    when /\APoint/ then point
    when "Scalar" then Array.new(rand(1..4)) { float }
    when "Range" then rand(-2..3)..rand(-2..3)
    when "TermCriteria" then [rand(0..3), rand(-1..20), float]
    when "RotatedRect" then rotated_rect
    when "String", "string" then pick([".png", ".jpg", ".bmp", ".webp", ".tiff", "aあ", "", "%s"])
    when "path" then "/nonexistent/#{rand(9)}.png"
    when "bytes" then pick([mat_bytes, Random.new(rand(99)).bytes(rand(0..200))])
    else raise NotImplementedError, "no arguments for #{type}"
    end
  end

  def any_input(type)
    return mat if type == "InOut" || rand(6).positive?

    pick([-> { contour }, -> { Array.new(rand(1..5)) { float } }, -> { float }]).call
  end

  def int
    return rand(-1..8) unless @hostile && rand(3).zero?

    pick(ITERATING.include?(@name) ? INTS[..-2] : INTS)
  end

  def small = pick(@hostile ? [-1, 0, 1, 2, 3, 5, 7, 31, 50] : [1, 3, 5, 7, 9])
  def float = pick(@hostile ? FLOATS : [0, 0.5, 1, 1.5, 2, 30, 100])
  def near = @hostile ? rand(-300..300) : rand(0..30)
  def point = @hostile && rand(4).zero? ? [pick(INTS), pick(INTS)] : [near, near]
  def contour = Contour.new(Array.new(rand(0..12)) { point })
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

  attr_reader :calls, :failures

  def initialize(log)
    @log = log
    @calls = 0
    @failures = []
  end

  def run(finish)
    while now < finish
      File.write("#{@log}.seed", "") # restarts the clock of watch
      reader, writer = IO.pipe
      pid = fork { child(finish, writer) }
      writer.close
      status = watch(pid)
      @calls += reader.read.to_i
      reader.close
      next if status == :ok

      @failures << [File.read("#{@log}.seed").to_i, status, stack]
    end
  end

  private

  def now = Process.clock_gettime(Process::CLOCK_MONOTONIC)

  def child(finish, writer)
    $stderr.reopen("#{@log}.err", "w") # OpenCV warnings and crash reports
    $stdout.reopen(File::NULL)
    Process.setrlimit(Process::RLIMIT_AS, MEMORY)
    Process.setrlimit(Process::RLIMIT_CORE, 0)
    RbCV.num_threads = 1
    calls = 0
    known = @failures.map { |failed, _| FuzzCall.new(failed).name }
    while now < finish
      seed = Random.rand(2**40)
      next if known.include?(FuzzCall.new(seed).name)

      File.write("#{@log}.seed", seed)
      FuzzCall.new(seed).run
      calls += 1
    end
    writer.write(calls)
    writer.close
    exit!(true)
  end

  def watch(pid)
    loop do
      _, status = Process.wait2(pid, Process::WNOHANG)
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
    lines.filter_map { |line| line[/libopencv\S*\((_Z\w+)/, 1] }.first(2).join(" < ")
  end
end

if ARGV[0] == "replay"
  call = FuzzCall.new(Integer(ARGV[1]))
  puts call
  $stdout.flush
  call.run
  exit
end

covered = (FUZZ_SIGNATURES + FuzzCall::HANDWRITTEN).map { |signature| signature.first(2) }
trivial = %i[rows cols shape channels type empty? dup size each ==]
missing = [RbCV::Mat, RbCV::Contour].flat_map do |owner|
  names = owner.instance_methods(false) - trivial - (owner == RbCV::Contour ? %i[to_a] : [])
  names.reject { |name| covered.include?([owner.name.split("::").last, name]) }
end
abort "Add these methods to HANDWRITTEN in #{__FILE__}: #{missing.join(", ")}" unless missing.empty?

seconds = Integer(ARGV[0] || 25)
finish = Process.clock_gettime(Process::CLOCK_MONOTONIC) + seconds
workers = Dir.mktmpdir do |dir|
  list = Array.new(Integer(ARGV[1] || 4)) { |i| FuzzWorker.new("#{dir}/#{i}") }
  list.map { |worker| Thread.new { worker.run(finish) } }.each(&:join)
  list
end
puts "#{workers.sum(&:calls)} calls finished"
failures = workers.flat_map(&:failures).group_by { |seed, status, _| [FuzzCall.new(seed).name, status] }
failures.sort_by { |key, _| key.map(&:to_s) }.each do |(name, status), list|
  seed, _, stack = list.first
  puts "#{name} #{status} #{list.size} times, replay #{seed}", "  #{FuzzCall.new(seed)}"[0, 400], "  #{stack}"
end
exit failures.empty?
