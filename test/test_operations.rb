# frozen_string_literal: true

require "test_helper"

class TestOperations < Minitest::Test
  include RbCV

  # 4x3, value = 10 * y + x
  def grid = Mat.from_binary([0, 1, 2, 3, 10, 11, 12, 13, 20, 21, 22, 23].pack("C*"), 3, 4)
  def square = Mat.new(40, 50).rectangle([10, 20], [19, 29], 255, thickness: FILLED)
  def box(size) = Mat.structuring_element(MORPH_RECT, [size, size])
  def white(mat) = mat.to_binary.count("\xFF".b)

  def test_pixels
    assert_equal [12], grid[2, 1]
    assert_equal [1, 2, 3], Mat.from_binary("\1\2\3", 1, 1, CV_8UC3)[0, 0]
    assert_equal [-1.5], Mat.from_binary([-1.5].pack("e"), 1, 1, CV_32FC1)[0, 0]
    assert_equal [-(2**62) - 1], Mat.from_binary([-(2**62) - 1].pack("q"), 1, 1, CV_64SC1)[0, 0]
    assert_equal [(2**64) - 1], Mat.from_binary([(2**64) - 1].pack("Q"), 1, 1, CV_64UC1)[0, 0]
    assert_equal [(2**32) - 1], Mat.from_binary([(2**32) - 1].pack("L"), 1, 1, CV_32UC1)[0, 0]
    [[-1, 0], [0, -1], [4, 0], [0, 3]].each { |x, y| assert_raises(IndexError) { grid[x, y] } }
  end

  def test_geometry
    crop = grid.crop(1, 1, 2, 2)
    assert_equal [11, 12, 21, 22], crop.to_binary.bytes
    assert_equal [3, 2, 1, 0], grid.flip(1).to_binary.bytes.first(4)
    assert_equal [20, 21, 22, 23], grid.flip(0).to_binary.bytes.first(4)
    turned = grid.rotate(ROTATE_90_CLOCKWISE)
    assert_equal [4, 3], [turned.rows, turned.cols]
    assert_equal [20, 10, 0], turned.to_binary.bytes.first(3)
    [[3, 0, 2, 1], [-1, 0, 1, 1], [0, 0, -1, 1], [1, 0, (2**31) - 1, 1]].each do |args|
      assert_raises(ArgumentError, args.inspect) { grid.crop(*args) }
    end
    assert_raises(ArgumentError) { grid.rotate(9) }
  end

  def test_morphology
    assert_equal 100, white(square)
    assert_equal 64, white(square.erode(box(3)))
    assert_equal 144, white(square.dilate(box(3)))
    assert_equal 196, white(square.dilate(box(3), iterations: 2))
    noisy = square.line([1, 1], [1, 1], 255)
    assert_equal 101, white(noisy)
    assert_equal 100, white(noisy.morphology_ex(MORPH_OPEN, box(3)))
    assert_raises(Error) { square.erode(box(3), iterations: -(2**31), border_type: 99) }
    assert_raises(Error) { square.median_blur(2) }
  end

  def test_thresholds
    binary = square.threshold(0, 255, THRESH_BINARY | THRESH_OTSU)
    assert_includes 0...255, binary.value
    assert_equal 100, white(binary.image)
    adaptive = [255, ADAPTIVE_THRESH_MEAN_C, THRESH_BINARY]
    assert_equal 0, square.adaptive_threshold(*adaptive, 5, -10)[0, 0].first
    assert_raises(Error) { square.adaptive_threshold(*adaptive, 4, 0) }
    assert_equal [0, 255, 255, 0], grid.in_range(11, 12).to_binary.bytes[4, 4]
    color = Mat.new(1, 1, CV_8UC3)
    assert_equal [255], color.in_range([0, 0, 0], [1, 1, 1])[0, 0]
    assert_equal [0], color.in_range([0, 0, 1], [1, 1, 1])[0, 0]
  end

  def test_contour_measurements
    contour = square.find_contours(RETR_EXTERNAL, CHAIN_APPROX_SIMPLE).contours.first
    assert_equal Rect.new(10, 20, 10, 10), contour.bounding_rect
    assert_in_delta 81.0, contour.area
    assert_in_delta 36.0, contour.arc_length(true)
    assert_in_delta 27.0, contour.arc_length(false)
    bumpy = Contour.new([[0, 0], [50, 1], [100, 0], [100, 100], [0, 100]])
    assert_equal 4, bumpy.approx_poly_dp(5, true).size
    assert_raises(Error) { bumpy.approx_poly_dp(-1, true) }
    # OpenCV looked for the farthest point forever.
    broken = Mat.from_array([[[0, 0]], [[Float::NAN, 1]], [[2, 5]]], CV_32FC2)
    assert_raises(ArgumentError) { broken.approx_poly_dp(3, false) }
    # OpenCV walked around the points forever.
    thin = Mat.from_array([[[0, 0]], [[1, 1e-6]], [[1, 0]], [[0, 1e-6]]], CV_32FC2)
    assert_raises(ArgumentError) { thin.min_enclosing_triangle }
  end

  def test_contour_is_enumerable
    points = [[1, 2], [3, 4], [5, 6]]
    contour = Contour.new(points)
    assert_equal points, contour.map(&:to_a)
    assert_equal [1, 3, 5], contour.map(&:x)
    assert_equal contour, Contour.new(contour.to_a)
    assert_equal 3, contour.each.size
    assert_equal contour, Contour.new(points)
    refute_equal contour, Contour.new(points.first(2))
    assert_equal 1, [contour, Contour.new(points), contour.dup].uniq.size
    assert_equal [true, false], [contour.freeze.clone, contour.dup].map(&:frozen?)
    assert_match(/\A#<RbCV::Contour/, contour.inspect)
    drawn = [contour, points].map { |c| Mat.new(9, 9).draw_contours([c], -1, 255).to_binary }
    assert_equal(*drawn)
    assert_raises(TypeError) { Contour.new([1]) }
    assert_raises(ArgumentError) { Contour.new([[1, 2, 3]]) }
  end
end
