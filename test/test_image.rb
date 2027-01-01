# frozen_string_literal: true

require "test_helper"
require "pathname"
require "timeout"
require "tmpdir"

class TestImage < Minitest::Test
  include RbCV

  def canvas(type = CV_8UC3) = Mat.new(100, 120, type)
  def pixel(mat, x, y) = mat.to_binary.byteslice(((y * mat.cols) + x) * mat.channels, mat.channels).bytes

  def test_file_round_trip
    m = canvas.rectangle([10, 10], [50, 50], [1, 2, 3], thickness: FILLED)
    Dir.mktmpdir do |dir|
      path = Pathname(dir) / "画像.png"
      assert_same m, m.imwrite(path)
      assert_equal m.to_binary, Mat.imread(path).to_binary
      assert_equal 1, Mat.imread(path.to_s, IMREAD_GRAYSCALE).channels
      assert_raises(Error) { Mat.imread("#{dir}/missing.png") }
      assert_raises(Error) { m.imwrite("#{dir}/missing/a.png") }
      assert_raises(Error) { m.imwrite("#{dir}/a.unknown") }
      assert_raises(ArgumentError) { Mat.imread("#{path}\0x") }
    end
  end

  def test_memory_round_trip
    m = canvas.circle([60, 50], 20, [9, 8, 7])
    assert_equal m.to_binary, Mat.imdecode(m.imencode(".png"), IMREAD_COLOR).to_binary
    assert_raises(Error) { Mat.imdecode("not an image", IMREAD_COLOR) }
    assert_raises(ArgumentError) { Mat.imdecode("", IMREAD_COLOR) }
  end

  def test_filters_return_new_mats
    m = canvas.rectangle([20, 20], [80, 80], [255, 0, 0], thickness: FILLED)
    before = m.to_binary
    small = m.resize([60, 50], interpolation: INTER_AREA)
    assert_equal [50, 60], [small.rows, small.cols]
    gray = m.cvt_color(COLOR_BGR2GRAY)
    assert_equal [29], pixel(gray, 50, 50) # 0.114 * 255
    binary = gray.threshold(10, 7, THRESH_BINARY)
    assert_equal [10.0, [7]], [binary.value, pixel(binary.image, 50, 50)]
    blurred = pixel(gray.gaussian_blur([9, 9], 0), 20, 50).first
    assert_includes 1..28, blurred
    edges = gray.canny(10, 30)
    assert_equal [0], pixel(edges, 50, 50)
    assert_includes edges.to_binary.bytes, 255
    assert_equal before, m.to_binary
  end

  def test_contours
    m = canvas(CV_8UC1).rectangle([10, 20], [30, 40], 255, thickness: FILLED)
    m.find_contours(RETR_EXTERNAL, CHAIN_APPROX_SIMPLE) => { contours:, hierarchy: }
    assert_equal [[[10, 20], [10, 40], [30, 40], [30, 20]]], [contours.first.map(&:to_a)]
    assert_equal 1, contours.size
    assert_equal [[[-1, -1, -1, -1]]], hierarchy.to_a
    drawn = canvas.draw_contours(contours, -1, [0, 0, 255], thickness: FILLED)
    assert_equal [0, 0, 255], pixel(drawn, 20, 30)
    assert_equal [0, 0, 0], pixel(drawn, 50, 50)
    assert_equal [], canvas(CV_8UC1).find_contours(RETR_EXTERNAL, CHAIN_APPROX_SIMPLE).contours
    assert_raises(ArgumentError) { Mat.new(0, 5).find_contours(RETR_EXTERNAL, 5) } # used to segfault
    assert_raises(ArgumentError) { Mat.new(5, 0).pyr_up } # so did this
  end

  def test_drawing_modifies_and_returns_self
    m = canvas
    assert_same m, m.line([0, 5], [100, 5], [1, 2, 3])
    assert_equal [1, 2, 3], pixel(m, 50, 5)
    before = m.to_binary
    m.put_text("Hi", [10, 80], FONT_HERSHEY_SIMPLEX, 1, 255)
    refute_equal before, m.to_binary
    assert_raises(FrozenError) { m.freeze.line([0, 0], [1, 1], 0) }
  end

  def test_bad_arguments_raise
    m = canvas
    gray = canvas(CV_8UC1)
    ten_channels = Mat.new(9, 9, CV_8UC1 + (9 * (CV_8UC2 - CV_8UC1)))
    assert_equal 810, ten_channels.to_binary.bytesize
    [
      -> { m.gaussian_blur([4, 4], 0) }, -> { m.resize([0, 0]) }, -> { m.resize([-1, 5]) },
      -> { m.resize([5, 5], interpolation: 99) },
      -> { m.cvt_color(9999) }, -> { m.cvt_color(-1) }, -> { gray.cvt_color(COLOR_BGR2GRAY) },
      -> { m.find_contours(RETR_LIST, CHAIN_APPROX_NONE) }, -> { gray.find_contours(99, 1) },
      -> { Mat.new(0, 0).resize([5, 5]) }, -> { Mat.new(0, 0).imencode(".png") },
      -> { m.threshold(1, 255, THRESH_OTSU) }, -> { m.circle([1, 1], -1, 0) },
      -> { m.line([0, 0], [1, 1], 0, thickness: 10**6) },
      -> { ten_channels.line([0, 0], [1, 1], 0) }
    ].each_with_index { |f, i| assert_raises(Error, "case #{i}", &f) }
    [
      -> { m.line([1], [1, 1], 0) }, -> { m.line([0, 0], [1, 1], []) },
      -> { m.line([0, 0], [1, 1], [1, 2, 3, 4, 5]) }, -> { m.draw_contours([[[1, 2, 3]]], 0, 0) },
      -> { m.line([0, 0], [1, 1], 0, bogus: 1) }, -> { m.canny(1) }
    ].each_with_index { |f, i| assert_raises(ArgumentError, "case #{i}", &f) }
    [
      -> { m.line(nil, [1, 1], 0) }, -> { m.line(["a", 1], [1, 1], 0) }, -> { m.line([0, 0], [1, 1], nil) },
      -> { m.draw_contours(1, 0, 0) }, -> { Mat.imread(nil) }, -> { Mat.imdecode(nil, IMREAD_COLOR) }
    ].each_with_index { |f, i| assert_raises(TypeError, "case #{i}", &f) }
  end

  def test_other_threads_run_and_can_interrupt
    m = Mat.new(4000, 4000, CV_8UC3)
    ticks = 0
    ticker = Thread.new do
      loop do
        ticks += 1
        sleep 0.001
      end
    end
    5.times { m.gaussian_blur([31, 31], 0) }
    assert_operator ticks, :>, 10
    assert_raises(Timeout::Error) { Timeout.timeout(0.05) { loop { m.gaussian_blur([31, 31], 0) } } }
    worker = Thread.new { loop { m.gaussian_blur([31, 31], 0) } }
    sleep 0.05
    worker.kill
    assert worker.join(5), "worker did not stop"
  ensure
    ticker&.kill
  end
end
