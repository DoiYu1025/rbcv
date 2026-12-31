# frozen_string_literal: true

require "test_helper"

# Points, sizes and rectangles, and the objects that hold several results of one method.
class TestValues < Minitest::Test
  include RbCV

  def test_values_are_arguments_too
    image = Mat.new(50, 80).rectangle(Rect.new(10, 20, 15, 5), 255, FILLED)
    square = image.find_contours(RETR_EXTERNAL, CHAIN_APPROX_SIMPLE).contours.first.bounding_rect
    assert_equal Rect.new(10, 20, 15, 5), square
    assert_equal image.crop(10, 20, 15, 5), image.crop(square)
    assert_equal image.crop(square), image.crop([10, 20, 15, 5])
    assert_equal [255], image[*image.min_max_loc.max_loc]
    assert_equal [6, 4], image.resize(Size.new(4, 6)).shape
    blob = image.blob_from_image(1, Size.new(8, 8))
    assert_equal [1, 1, 8, 8], blob.shape
    assert_raises(TypeError) { image.resize(Point.new(4, 6)) }
    assert_raises(TypeError) { image.circle(Size.new(4, 6), 1, 255) }
    assert_raises(ArgumentError) { image.crop(Rect.new(70, 0, 20, 5)) }
  end

  def test_lists_of_points
    points = [Point.new(0, 0), Point.new(10, 0), Point.new(0, 10)]
    contour = Contour.new(points)
    assert_equal points, contour.to_a
    assert_equal contour, Contour.new([[0, 0], [10, 0], [0, 10]])
    assert_equal contour.area, Mat.from_array(points, CV_32FC1).contour_area
    assert_equal Mat.from_array([[0.5, 1, 2]], CV_32FC1), Mat.from_array([Point3.new(0.5, 1, 2)], CV_32FC1)
    assert_equal Mat.from_array([[[0.5, 1]]], CV_32FC2), Mat.from_array([[Point.new(0.5, 1)]], CV_32FC2)
    drawn = [contour, points].map { |c| Mat.new(20, 20).draw_contours([c], -1, 255) }
    assert_equal(*drawn)
  end

  def test_numbers
    exact = Rect.new(0.6, 1.2, 3.5, 4.4)
    assert_equal Rect.new(1, 1, 4, 4), exact.round
    assert_equal [0.6, 1.2, 3.5, 4.4], exact.to_a
    Point.new(2, 3) => [x, y]
    assert_equal [2, 3], [x, y]
    assert_equal Point.new(1, 2), KeyPoint.new([1, 2], 3).pt
    assert_equal Size.new(4, 5), RotatedRect.new([1, 2], [4, 5], 0).size
    assert_equal [TERM_CRITERIA_COUNT, 3, 0.5], TermCriteria.new(TERM_CRITERIA_COUNT, 3, 0.5).to_a
  end

  def test_results_have_names
    range = Mat.from_array([[3, 1], [9, 5]], CV_8UC1).min_max_loc
    assert_instance_of Mat::MinMaxLocResult, range
    assert_kind_of Data, range
    range => { max_val:, max_loc: }
    assert_equal [9.0, Point.new(0, 1)], [max_val, max_loc]
    assert_equal %i[min_val max_val min_loc max_loc], range.to_h.keys
  end

  # One object for each thing, instead of one list for each of its values.
  def test_lists_of_results
    boxes = [[0, 0, 10, 10], [50, 50, 5, 5], [80, 80, 5, 5]]
    found = DNN.soft_nms_boxes(boxes, [0.5, 0.75, 0.1], 0.3, 0.5)
    assert_equal [1, 0], found.map(&:index)
    assert_equal [0.75, 0.5], found.map(&:score)
    assert_equal [], DNN.soft_nms_boxes([], [], 0.3, 0.5)
  end

  def test_results_survive_compaction
    skip "GC.compact is not supported" unless GC.respond_to?(:verify_compaction_references)

    code = <<~RUBY
      m = RbCV::Mat.new(8, 8).rectangle([2, 2, 3, 3], 9)
      GC.verify_compaction_references(toward: :empty, expand_heap: true)
      GC.stress = true
      print m.min_max_loc.max_loc.to_a, m.threshold(3, 5, 0).image.class, RbCV::DNN.soft_nms_boxes([[0, 0, 9, 9]], [1], 0, 1).size
    RUBY
    output = IO.popen([RbConfig.ruby, "-I#{File.expand_path("../lib", __dir__)}", "-rrbcv", "-e", code], &:read)
    assert_equal "[2, 2]RbCV::Mat1", output
  end

  def test_faces
    points = [[1.5, 2], [3, 2], [2, 3], [1, 4], [3, 4]].map { |x, y| Point.new(x, y) }
    face = DetectedFace.new(Rect.new(0, 1, 5, 6), *points, 0.9)
    assert_equal points, face.landmarks
    assert_equal [0, 1, 5, 6, 1.5, 2, 3, 2, 2, 3, 1, 4, 3, 4, 0.9], face.to_a
  end
end
