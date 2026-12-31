# frozen_string_literal: true

require "test_helper"
require_relative "fuzz_usual"
require "stringio"
require "tmpdir"

# Classes for the settings and results of single functions, blocks and IO objects.
class TestSpecialTypes < Minitest::Test
  include RbCV

  VIDEO = File.expand_path("fixtures/gray.avi", __dir__)

  def square = Mat.new(50, 50).rectangle([10, 10], [29, 29], 255, FILLED)
  def points = Mat.from_array([[0, 0], [50, 3], [4, 60], [70, 80], [20, 30], [33, 7]], CV_32FC1)

  def test_moments
    moments = square.moments(true)

    assert_equal [400, 19.5, 19.5], [moments.m00, moments.m10 / moments.m00, moments.m01 / moments.m00]
    assert_in_delta 1.0 / 6, moments.hu_moments[0, 0].first, 1e-3

    contour = square.find_contours(RETR_EXTERNAL, CHAIN_APPROX_SIMPLE).contours.first

    assert_equal 19 * 19, contour.moments.m00
    assert_equal 3, Moments.new(m00: 3).m00
  end

  def test_earth_movers_distance
    here = Mat.from_array([[1, 0], [1, 1]], CV_32FC1)
    there = Mat.from_array([[1, 2], [1, 3]], CV_32FC1)

    moved = here.emd(there, DIST_L2)
    assert_equal [2.0, nil, [[1, 0], [0, 1]]], [moved.distance, moved.lower_bound, moved.flow.to_a]
    assert_equal 2.0, here.emd(there, DIST_L2, lower_bound: 1.0).lower_bound

    costs = Mat.from_array([[5, 1], [1, 5]], CV_32FC1)

    assert_equal 1.0, here.emd(there, DIST_USER, costs).distance
    assert_raises(ArgumentError) { here.emd(there, DIST_USER) }
  end

  def test_minimum_spanning_tree
    edges = [MSTEdge.new(0, 1, 1), MSTEdge.new(1, 2, 5), MSTEdge.new(0, 2, 2)]
    [MST_PRIM, MST_KRUSKAL].each do |algorithm|
      tree = RbCV.build_mst(3, edges, algorithm)

      assert_equal([[0, 1, 1.0], [0, 2, 2.0]], tree.map { |edge| [edge.source, edge.target, edge.weight] })
    end
    assert_raises(RbCV::Error) { RbCV.build_mst(4, edges, MST_PRIM) }
    assert_raises(ArgumentError) { RbCV.build_mst(3, [MSTEdge.new(-1, 1, 1)], MST_PRIM) }
  end

  def test_reduce_and_filter_with_settings
    mat = Mat.from_array([[1, 2], [3, 4]], CV_32FC1)

    assert_equal [[4, 6]], mat.reduce(ReduceParams.new(rtype: REDUCE_SUM, axes: [0])).to_a

    settings = Filter2DParams.new(ddepth: CV_32FC1, scale: 2, shift: 1)

    assert_equal [[3, 5], [7, 9]], mat.filter2d(Mat.from_array([[1]], CV_32FC1), settings).to_a
  end

  def test_robust_estimation_with_settings
    settings = UsacParams.new(threshold: 2.0, parallel: true)

    assert_predicate settings, :parallel?
    homography = points.find_homography(points.add([3]), settings)

    assert_in_delta 3, homography.matrix[2, 0].first, 1e-6
    assert_equal 6, homography.mask.count_non_zero
  end

  def test_fonts
    font = FontFace.new("sans")
    image = Mat.new(60, 200, CV_8UC3)

    ending = image.put_text("Hello あ", [5, 40], [255, 255, 255], font, 20)

    assert_operator ending.x, :>, 50
    assert_equal 40, ending.y
    assert_operator image.mean.first, :>, 0

    place = RbCV.text_size([200, 60], "Hello", [5, 40], font, 20)

    assert_equal 5, place.x
    assert_operator RbCV.text_size([200, 60], "Hello Hello", [5, 40], font, 20).width, :>, place.width
  end

  def test_variable_fonts
    font = FontFace.new("sans")
    weight = VideoWriter.fourcc("w", "g", "h", "t")
    font.instance = [weight, 700 << 16]

    assert_equal [weight, 700 << 16], font.instance
  end

  def test_missing_fonts
    assert_equal "sans", FontFace.new("sans").name
    error = assert_raises(RbCV::Error) { FontFace.new("/nonexistent.ttf") }

    assert_match(/cannot load the font/, error.message)
    assert_raises(RbCV::Error) { FontFace.new.set("/nonexistent.ttf") }
  end

  def test_animations
    frames = [FuzzUsual.color, FuzzUsual.color.bitwise_not]
    animation = Animation.new(loop_count: 2, frames: frames, durations: [100, 200])
    Dir.mktmpdir do |dir|
      %w[.png .webp .gif].each do |extension|
        animation.imwrite("#{dir}/a#{extension}")
        read = Animation.imread("#{dir}/a#{extension}")

        assert_equal [2, 2, [100, 200]], [read.loop_count, read.frames.size, read.durations]
        assert_equal 1, Animation.imdecode(animation.imencode(extension), 1, 1).frames.size
      end
      assert_equal frames.last.to_binary, Animation.imread("#{dir}/a.png").frames.last.to_binary
    end
  end

  def test_wrong_animations
    frames = [FuzzUsual.color, FuzzUsual.texture]

    assert_raises(ArgumentError) { Animation.new.imencode(".gif") }
    assert_raises(ArgumentError) { Animation.new(frames: frames, durations: [1]).imencode(".gif") }
    assert_raises(ArgumentError) { Animation.new(frames: frames, durations: [1, 1]).imencode(".gif") }
    assert_raises(RbCV::Error) { Animation.imread("/nonexistent.gif") }
  end

  def test_rectangle_from_three_corners
    rectangle = RotatedRect.from_points([0, 0], [10, 0], [10, 5])

    assert_equal [Point.new(5.0, 2.5), Size.new(10.0, 5.0)], [rectangle.center, rectangle.size]
    assert_raises(RbCV::Error) { RotatedRect.from_points([0, 0], [10, 0], [11, 5]) }
  end

  def test_octree_with_colors
    cloud = FuzzUsual.cloud
    tree = Octree.create_with_resolution(0.1, cloud, cloud)
    found = tree.radius_nn_search_with_colors([0.1, 0.1, 0], 0.2)

    assert_operator found.count, :>, 1
    assert_equal found.points.to_a, found.colors.to_a
  end

  # OpenCV does this with an old engine and OpenVINO only.
  def test_async
    refute_predicate AsyncArray.new, :valid?
    assert_raises(RbCV::Error) { AsyncArray.new.get }
    assert_raises(RbCV::Error) { FuzzUsual.prepared_net.forward_async }
  end
end

class TestVideoFromIO < Minitest::Test
  include RbCV

  # Hands out a video, and does something in between.
  class Source < StringIO
    attr_accessor :action

    def read(...)
      action&.call
      super
    end
  end

  VIDEO = File.binread(File.expand_path("fixtures/gray.avi", __dir__))

  def video(source) = VideoCapture.new(source, CAP_FFMPEG, [])

  def test_the_frames_are_the_same
    expected = VideoCapture.new(File.expand_path("fixtures/gray.avi", __dir__), CAP_FFMPEG).map(&:to_binary)

    assert_equal(expected, video(StringIO.new(VIDEO)).map(&:to_binary))
    File.open(File.expand_path("fixtures/gray.avi", __dir__), "rb") do |file|
      assert_equal(expected, video(file).map(&:to_binary))
    end
  end

  def test_the_source_stays_alive
    videos = Array.new(20) { video(StringIO.new(VIDEO.dup)) }
    GC.start
    GC.compact if GC.respond_to?(:compact)

    assert_equal([10], videos.map(&:count).uniq)
  end

  def test_errors_of_the_source
    source = Source.new(VIDEO)
    source.action = -> { raise IOError, "broken" }

    assert_equal "broken", assert_raises(IOError) { video(source) }.message
    source.action = -> { throw :out, 5 }

    assert_equal 5, catch(:out) { video(source) }
    source.action = nil

    assert_equal 10, video(source).count
  end

  def test_the_source_cannot_use_the_video
    source = Source.new(VIDEO)
    opened = video(source)
    source.action = -> { opened.read }

    assert_raises(RbCV::Error) { opened.to_a }
  end

  def test_not_a_source
    assert_raises(TypeError) { video(Object.new) }
    assert_raises(RbCV::Error) { video(StringIO.new("no video")) }
  end
end

class TestWindowBlocks < Minitest::Test
  include RbCV

  def test_without_a_window
    skip "a window system is there" unless RbCV.current_ui_framework.empty?

    assert_raises(RbCV::Error) { RbCV.create_trackbar("size", "window", 1, 10) { flunk } }
    assert_raises(RbCV::Error) { RbCV.create_button("button") { flunk } }
    assert_nil(RbCV.set_mouse_callback("window") { flunk })
  end

  def test_wrong_values
    assert_raises(ArgumentError) { RbCV.create_trackbar("size", "window", 11, 10) { flunk } }
    assert_raises(ArgumentError) { RbCV.create_trackbar("size", "window", 0, -1) { flunk } }
  end
end
