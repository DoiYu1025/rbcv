# frozen_string_literal: true

require "test_helper"

class TestFoundLines < Minitest::Test
  include RbCV

  def test_hough_lines
    image = Mat.new(100, 100).line([0, 40], [99, 40], 255)
    line = image.hough_lines(1, Math::PI / 180, 80).first
    assert_equal 40.0, line.rho
    assert_in_delta Math::PI / 2, line.theta, 1e-5
    assert_nil line.votes
    assert_equal line.with(votes: 100), image.hough_lines_with_accumulator(1, Math::PI / 180, 80).first
    assert_empty Mat.new(100, 100).hough_lines(1, Math::PI / 180, 80)

    points = Mat.from_array((0..9).map { |x| [[x * 5, 20]] }, CV_32SC2)
    found = points.hough_lines_point_set(5, 5, 0, 50, 1, 0, Math::PI, Math::PI / 180).first
    assert_equal [10, 20.0], [found.votes, found.rho]
    assert_in_delta Math::PI / 2, found.theta, 0.01
  end

  def test_line_segments
    image = Mat.new(100, 100).line([10, 40], [80, 40], 255)
    segments = image.hough_lines_p(1, Math::PI / 180, 50, min_line_length: 50)
    assert_equal [LineSegment.new([10, 40], [80, 40])], segments
    assert_kind_of Integer, segments.first.pt1.x
    assert_empty Mat.new(9, 9).hough_lines_p(1, 0.1, 50)

    canvas = Mat.new(100, 100)
    segments.each { |segment| canvas.line(*segment, 255) }
    assert_equal image, canvas
    exact = LineSegment.new([10.2, 39.9], [79.8, 40.1])
    assert_equal segments.first, exact.round
    case exact
    in [Point => from, { x: }] then assert_equal [10.2, 79.8], [from.x, x]
    end
  end

  def test_hough_circles
    image = Mat.new(200, 200).circle([80, 120], 30, 255, thickness: FILLED).gaussian_blur([5, 5], 0)
    arguments = [HOUGH_GRADIENT, 1, 50, 100, 15]
    circle = image.hough_circles(*arguments).first
    assert_in_delta 80, circle.center.x, 2
    assert_in_delta 120, circle.center.y, 2
    assert_in_delta 30, circle.radius, 2
    assert_nil circle.votes
    voted = image.hough_circles_with_accumulator(*arguments).first
    assert_operator voted.votes, :>=, 15
    assert_equal circle, voted.with(votes: nil)
    assert_empty Mat.new(50, 50).hough_circles(*arguments)
  end

  def test_shapes_of_contours
    contour = Contour.new([[0, 0], [50, 40], [100, 0], [100, 100], [0, 100]])
    defects = contour.convexity_defects(contour.convex_hull(return_points: false))
    assert_equal 1, defects.size
    assert_equal({ start_index: 0, end_index: 2, farthest_pt_index: 1, depth: 40.0 }, defects.first.to_h)
    square = Contour.new([[0, 0], [9, 0], [9, 9], [0, 9]])
    assert_empty square.convexity_defects(square.convex_hull(return_points: false))

    line = Contour.new([[0, 5], [10, 5], [20, 5]]).fit_line(DIST_L2, 0, 0.01, 0.01)
    assert_equal [1.0, 0.0], line.direction.to_a.map(&:abs)
    assert_equal Point.new(10.0, 5.0), line.point
    space = Mat.from_array([[[0, 1, 2]], [[0, 1, 4]], [[0, 1, 6]]], CV_32FC3).fit_line(DIST_L2, 0, 0.01, 0.01)
    assert_equal Point3.new(0.0, 1.0, 4.0), space.point
    assert_in_delta 1, space.direction.z.abs
  end
end
