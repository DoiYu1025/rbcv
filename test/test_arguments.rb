# frozen_string_literal: true

require "test_helper"

# Forms of arguments and results that make chains of calls short.
class TestArguments < Minitest::Test
  include RbCV

  SQUARE = [[0, 0], [0, 99], [99, 99], [99, 0]].freeze

  def setup
    @image = Mat.new(40, 60, CV_8UC3, color: [20, 40, 200])
    @image.rectangle([10, 10], [30, 30], [250, 200, 10], -1)
    @gray = @image.cvt_color(COLOR_BGR2GRAY)
  end

  def test_one_number_for_each_channel
    assert_equal [1, 3], [@gray.mean.size, @image.mean.size]
    assert_equal [1, 3], [@gray.sum.size, @image.sum.size]
    assert_equal [5.0], Mat.from_array([[2, 0], [0, 3]], type: CV_32FC1).trace
    assert_equal 2, @image.fill(@image.mean).mean_std_dev.to_h.size
    result = Mat.from_array([[1, 3]], type: CV_8UC1).mean_std_dev
    assert_equal [[2.0], [1.0]], [result.mean, result.stddev]
  end

  def test_points
    contour = Contour.new([[5, 5], [5, 15], [15, 15], [15, 5]])
    matrix = contour.get_perspective_transform(SQUARE)
    assert_in_delta 9.9, matrix[0, 0].then { |value| Array(value).first }, 1e-6
    floats = SQUARE.map { |x, y| Point.new(x.to_f, y) }
    assert_equal matrix, Mat.from_points(contour.to_a).get_perspective_transform(floats)
    assert_equal [3, 3], contour.find_homography(SQUARE).matrix.shape
    assert_equal [Point.new(1.0, 2.0), Point.new(3.5, 4.0)], Mat.from_points([[1, 2], [3.5, 4]]).points
    assert_equal [Point3.new(1.0, 2.0, 3.0)], Mat.from_points([[1, 2, 3]]).points
    assert_equal [Point.new(1.0, 2.0)], Mat.from_array([[1, 2]], type: CV_32FC1).points
    assert_raises(ArgumentError) { @gray.points }
    found = @gray.calc_optical_flow_pyr_lk(@gray, prev_pts: [[10, 10], [30.0, 30]])
    assert_equal [[1], [1]], found.status.to_a
    corners = @gray.corner_sub_pix([[10, 10]], [1, 1], [-1, -1], [:eps, 1, 1])
    assert_equal [Point.new(10, 10)], corners.points.map(&:round)
  end

  def test_pixels_are_integers
    error = assert_raises(ArgumentError) { @image.polylines([[[1.5, 2], [3, 4]]], true, 0) }
    assert_match(/round/, error.message)
    assert_raises(ArgumentError) { Mat.from_points([[1, 2], [1, 2, 3]]) }
    assert_raises(ArgumentError) { Mat.from_points([[1]]) }
  end

  def test_matrices
    kernel = [[0, -1, 0], [-1, 5, -1], [0, -1, 0]]
    assert_equal @image.filter2d(-1, Mat.from_array(kernel, type: CV_64FC1)), @image.filter2d(-1, kernel)
    assert_raises(ArgumentError) { @image.filter2d(-1, [[1, 2], [3]]) }
    points = [[0, 0, 0], [1, 0, 0], [1, 1, 0], [0, 1, 0]]
    camera = [[100, 0, 50], [0, 100, 50], [0, 0, 1]]
    seen = Mat.from_points(points).project_points([0, 0, 0], [0, 0, 5], camera, [0, 0, 0, 0])
    seen = seen.image_points if seen.respond_to?(:image_points)
    assert_in_delta 5.0, Mat.from_points(points).solve_pnp(seen, camera, nil).tvec.to_a.last.first, 1e-3
  end

  def test_kalman_filter
    filter = KalmanFilter.new(2, 1)
    filter.transition_matrix = [[1, 1], [0, 1]]
    filter.measurement_matrix = [[1, 0]]
    filter.process_noise_cov = [[1, 0], [0, 1]]
    filter.measurement_noise_cov = [[1]]
    filter.error_cov_post = [[1, 0], [0, 1]]
    filter.predict
    assert_equal [[2.25], [0.75]], filter.correct([3]).to_a
  end

  def test_left_out_arguments
    assert_equal [30, 20], @image.resize(fx: 0.5, fy: 0.5).size.to_a
    cut = @image.grab_cut(rect: [5, 5, 30, 30], iter_count: 1, mode: :init_with_rect)
    assert_equal cut.mask, @image.grab_cut(nil, [5, 5, 30, 30], nil, nil, 1, GC_INIT_WITH_RECT).mask
    assert_equal (40 * 60) - (21 * 21), @image.dup.flood_fill(seed_point: [0, 0], new_val: [0, 0, 0]).area
    assert_equal [40, 60], @gray.calc_optical_flow_farneback(
      @gray, pyr_scale: 0.5, levels: 1, winsize: 5, iterations: 1, poly_n: 5, poly_sigma: 1.1, flags: 0
    ).shape
    assert_equal @gray.convert_to(CV_32FC1), @gray.accumulate
    assert_equal CV_64FC1, @gray.convert_to(CV_64FC1).accumulate.type
    # What is really needed still is.
    error = assert_raises(ArgumentError) { @image.grab_cut(rect: [5, 5, 30, 30]) }
    assert_match(/iter_count/, error.message)
  end

  def test_calibration
    board = Array.new(48) { |i| [(i % 8).to_f, (i / 8).to_f, 0.0] }
    camera = [[200, 0, 80], [0, 200, 60], [0, 0, 1]]
    views = [[0.1, 0.2, 0], [0.3, -0.1, 0.1], [-0.2, 0.2, 0.05], [0.2, 0.3, -0.1]].map do |turn|
      seen = Mat.from_points(board).project_points(turn, [-3, -2, 12], camera, [0, 0, 0, 0])
      (seen.respond_to?(:image_points) ? seen.image_points : seen).points
    end
    found = RbCV.calibrate_camera([board] * 4, views, [160, 120], flags: %i[fix_k3 zero_tangent_dist])
    assert_in_delta 200.0, found.camera_matrix.to_a[0][0], 0.01
  end

  def test_copies_of_matchers
    matcher = BFMatcher.new(:hamming).add([Mat.new(3, 32, CV_8UC1, color: 1)])
    copies = [matcher.clone, matcher.dup, matcher.copy, matcher.copy(true)]
    assert_equal([1, 1, 1, 0], copies.map { |copy| copy.train_descriptors.size })
    assert_predicate matcher.clone(freeze: true), :frozen?
    assert_instance_of BFMatcher, matcher.dup
  end

  def test_names_in_the_documentation
    text = File.read(File.expand_path("../docs/api/rbcv.rb", __dir__))
    assert_includes text, "def gaussian_blur(ksize, sigma_x, sigma_y = 0, border_type = :default, hint = :default); end"
  end
end
