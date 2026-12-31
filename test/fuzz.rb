# frozen_string_literal: true

# Calls every method with hostile arguments, to find inputs that crash OpenCV
# instead of raising. Not part of `rake`: run it after changing the extension.
# Usage: bundle exec ruby -Ilib test/fuzz.rb [SECONDS] [PROCESSES]
require "rbcv"
require "tmpdir"

class Fuzz
  include RbCV

  INTS = [-(2**31), -300, -41, -1, 0, 1, 2, 3, 5, 31, 99, 255, (2**31) - 1].freeze
  FLOATS = [0, 1.5, -1, 255, 1e308, Float::NAN, Float::INFINITY].freeze
  # Trivial, covered by unit tests, or in need of files.
  SKIPPED = %i[rows cols channels type empty? clone dup to_binary imwrite to_a size each ==].freeze

  # One entry per method: a lambda that returns random arguments.
  ARGS = {
    imencode: -> { [%w[.png .jpg .bmp .webp .tiff x].sample] },
    resize: -> { [small, small, rand(-1..8)] },
    cvt_color: -> { [rand(-1..150)] },
    gaussian_blur: -> { [small, float] },
    median_blur: -> { [small] },
    threshold: -> { [float, float, rand(-1..20)] },
    adaptive_threshold: -> { [small, float, float, rand(-1..3), rand(-1..20)] },
    otsu_threshold: -> { [] },
    canny: -> { [float, float] },
    erode: -> { [small, rand(-2..5)] },
    dilate: -> { [small, rand(-2..5)] },
    morphology: -> { [rand(-1..9), small, rand(-2..5)] },
    in_range: -> { [color, color] },
    flip: -> { [int] },
    rotate: -> { [int] },
    crop: -> { [int, int, int, int] },
    :[] => -> { [int, int] },
    find_contours: -> { [rand(-1..5), rand(-1..6)] },
    line: -> { [point, point, color, small] },
    rectangle: -> { [point, point, color, small] },
    circle: -> { [point, small, color, small] },
    put_text: -> { ["aあ\0", near, color, rand(-1..3), small, rand(-1..20)] },
    # Extreme coordinates are slow here, not unsafe.
    draw_contours: -> { [Array.new(rand(0..3)) { Array.new(rand(0..4)) { near } }, color, small] },
    area: -> { [] },
    arc_length: -> { [[true, false].sample] },
    bounding_rect: -> { [] },
    approx_poly: -> { [float, [true, false].sample] }
  }.freeze

  def self.check_coverage
    methods = Mat.instance_methods(false) + Contour.instance_methods(false)
    missing = methods - ARGS.keys - SKIPPED
    abort "Add these methods to ARGS or SKIPPED in #{__FILE__}: #{missing.join(", ")}" unless missing.empty?
  end

  def int = INTS.sample
  def small = [-1, 0, 1, 2, 3, 5, 7, 31, 50].sample
  def float = FLOATS.sample
  def point = [int, int]
  def near = [rand(-300..300), rand(-300..300)]
  def points = Array.new(rand(0..6)) { point }
  def color = Array.new(rand(1..4)) { float }
  def mat = Mat.new(rand(0..40), rand(0..40), rand(CV_8U..CV_32U) + (rand(0..4) * CHANNEL_STEP))

  CV_8U = CV_8UC1
  CV_32U = CV_32UC1
  CHANNEL_STEP = CV_8UC2 - CV_8UC1

  def run(seconds, log)
    finish = Process.clock_gettime(Process::CLOCK_MONOTONIC) + seconds
    calls = 0
    while Process.clock_gettime(Process::CLOCK_MONOTONIC) < finish
      name, args = ARGS.to_a.sample
      call(name, instance_exec(&args), log)
      calls += 1
    end
    File.write(log, "#{calls} calls survived")
  end

  private

  def call(name, args, log)
    if Mat.method_defined?(name)
      target = mat
      label = "Mat.new(#{target.rows}, #{target.cols}, #{target.type})"
    else
      target = Contour.new(points)
      label = "Contour.new(#{target.to_a})"
    end
    File.write(log, "#{name}(#{args.inspect[1..-2]}) on #{label}")
    target.public_send(name, *args)
  rescue StandardError
    # Raising is the correct answer to bad arguments.
  end
end

Fuzz.check_coverage
seconds = Integer(ARGV[0] || 25)
processes = Integer(ARGV[1] || 4)
ok = Dir.mktmpdir do |dir|
  pids = Array.new(processes) do |i|
    fork do
      $stderr.reopen("#{dir}/#{i}.err", "w") # OpenCV warnings and crash reports
      srand
      Fuzz.new.run(seconds, "#{dir}/#{i}")
    end
  end
  pids.each_with_index.map do |pid, i|
    _, status = Process.wait2(pid)
    puts "#{status.success? ? "ok" : "CRASHED (#{status})"}: #{File.read("#{dir}/#{i}")}"
    puts File.foreach("#{dir}/#{i}.err").grep(/libopencv\S*\(_Z/).first(5) unless status.success?
    status.success?
  end.all?
end
exit ok
