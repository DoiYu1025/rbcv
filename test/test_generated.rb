# frozen_string_literal: true

require "test_helper"

# How the methods made by bin/generate-bindings read arguments and return results.
class TestGenerated < Minitest::Test
  include RbCV

  def color = Mat.from_array([[[1, 2, 3], [4, 5, 6]]], CV_8UC3)
  def f64(rows) = Mat.from_array(rows, CV_64FC1)
  def f32(rows) = Mat.from_array(rows, CV_32FC1)

  def test_arguments_by_position_and_keyword
    m = Mat.new(20, 20).randu(0, 255)
    expected = m.gaussian_blur([5, 3], 1, 2).to_binary
    assert_equal expected, m.gaussian_blur([5, 3], 1, sigma_y: 2).to_binary
    assert_equal expected, m.gaussian_blur(sigma_y: 2, sigma_x: 1, ksize: [5, 3]).to_binary
    assert_equal expected, m.gaussian_blur([5, 3], 1, 2, nil, nil).to_binary
    {
      -> { m.gaussian_blur([5, 3]) } => /missing argument: sigma_x/,
      -> { m.gaussian_blur([5, 3], 1, bogus: 1) } => /unknown keyword.*bogus/,
      -> { m.gaussian_blur([5, 3], 1, ksize: [1, 1]) } => /given twice: ksize/,
      -> { m.flip(1, 2) } => /given 2, expected at most 1/,
      -> { m.gaussian_blur([5], 1) } => /expected a Size/
    }.each { |call, message| assert_match message, assert_raises(ArgumentError, &call).message }
    [-> { m.gaussian_blur(5, 1) }, -> { m.add(:a) }, -> { m.add(true) }, -> { m.add("a") },
     -> { m.arc_length(1) }, -> { m.copy_make_border(1, 1, 1, "1", 0) }].each { |f| assert_raises(TypeError, &f) }
  end

  def test_overloads
    m = color
    assert_equal 6.0, m.norm(NORM_INF)
    assert_equal 0.0, m.norm(m, NORM_L1)
    canvas = Mat.new(9, 9)
    assert_equal canvas.dup.rectangle([1, 1], [4, 4], 9).to_binary, canvas.dup.rectangle([1, 1, 4, 4], 9).to_binary
    assert_raises(TypeError) { canvas.rectangle(:a, 1, 1) }
    assert_equal [[5.0, 2.0]], Mat.divide(10, f32([[2, 5]])).to_a
    # A number where another overload expects a Mat used to segfault.
    identity = f64([[1, 0, 0], [0, 1, 0], [0, 0, 1]])
    assert_raises(StandardError) { identity.recover_pose(f64([[1, 2]]), f64([[1, 2]]), identity, 50.0, 1) }
  end

  def test_numbers_and_colors_as_operands
    assert_equal [11, 12, 13], color.add(10)[0, 0]
    # OpenCV took the color for an image if the other one was as small.
    [[1, 1], [3, 1], [1, 3], [4, 1], [20, 30]].each do |rows, cols|
      small = Mat.new(rows, cols, CV_8UC3).add(50)
      sum = small.add([100, 1, 0])
      assert_equal [[rows, cols], [150, 51, 50]], [sum.shape, sum[0, 0]]
      assert_equal [255], small.in_range([50, 0, 50], [50, 99, 60])[0, 0]
      difference = small.absdiff(10)
      assert_equal [CV_8UC3, [40, 40, 40]], [difference.type, difference[0, 0]]
    end
    assert_raises(ArgumentError) { color.add([1, 2]) }
    assert_equal [[2.0, 4.0]], f64([[1, 2]]).add([1, 2]).to_a
    assert_equal [2, 4, 6], color.add([1, 2, 3])[0, 0]
    assert_equal [0, 0, 1], color.subtract(2)[0, 0]
    assert_equal [255, 0], color.in_range([0, 0, 0], [3, 3, 3]).to_a.first
  end

  def test_class_methods_for_several_mats
    channels = color.split
    assert_equal [[1, 4]], channels.first.to_a
    assert_equal color.to_a, Mat.merge(channels).to_a
    assert_equal [[1, 4, 2, 5]], Mat.hconcat(channels.first(2)).to_a
    assert_equal [[1, 4], [2, 5]], Mat.vconcat(channels.first(2)).to_a
    histogram = Mat.calc_hist([Mat.from_array([[0, 0, 200]], CV_8UC1)], [0], nil, [2], [0, 256])
    assert_equal [2.0, 1.0], histogram.to_a.flatten
    target = Mat.new(1, 2)
    assert_same target, Mat.mix_channels([color], [target], [2, 0]).first
    assert_equal [[3, 6]], target.to_a
  end

  def test_module_functions
    assert_kind_of Integer, RbCV.tick_count
    before = RbCV.num_threads
    RbCV.num_threads = 2
    assert_equal 2, RbCV.num_threads
    assert_equal OPENCV_VERSION, RbCV.version_string
    assert_equal LineSegment.new([0, 5], [9, 5]), RbCV.clip_line([0, 0, 10, 10], [-5, 5], [20, 5])
    assert_nil RbCV.clip_line([0, 0, 10, 10], [-5, 50], [20, 50])
    text = RbCV.text_size("abc", FONT_HERSHEY_PLAIN, 1, 1)
    assert_operator text.size.width, :>, text.size.height
    assert_operator text.baseline, :>, 0
    refute_respond_to RbCV, :gaussian_blur
    assert_includes [true, false], OCL.opencl?
  ensure
    RbCV.num_threads = before if before
  end

  def test_rotated_rect
    contour = Contour.new([[10, 0], [20, 10], [10, 20], [0, 10]])
    rect = contour.min_area_rect
    assert_instance_of RotatedRect, rect
    rect.center.to_a.each { |v| assert_in_delta 10, v, 0.001 }
    assert_in_delta 200, rect.size.width * rect.size.height, 0.01
    assert_equal contour.map(&:to_a).sort, rect.box_points.to_a.map { |p| p.map(&:round) }.sort
    common = rect.rotated_rectangle_intersection(rect)
    assert_equal [INTERSECT_FULL, 8], [common.type, common.region.to_a.flatten.size]
    assert_operator Mat.new(30, 30).ellipse(rect, 255).count_non_zero, :>, 20
    assert_raises(TypeError) { Mat.new(9, 9).ellipse(nil, 255) }
  end

  def test_contour_methods
    contour = Contour.new([[0, 0], [10, 0], [5, 2], [10, 10], [0, 10]])
    refute_predicate contour, :convex?
    hull = contour.convex_hull
    assert_instance_of Contour, hull
    assert_predicate hull, :convex?
    assert_in_delta 100, hull.area
    assert_equal [0, 1, 3, 4], contour.convex_hull(return_points: false).to_a.flatten.sort
    assert_equal 1.0, contour.point_polygon_test([1, 1], false)
    assert_equal 0.0, contour.match_shapes(contour, CONTOURS_MATCH_I1, 0)
    circle = contour.min_enclosing_circle
    assert_in_delta 7.07, circle.radius, 0.01
    assert_in_delta 5, circle.center.x, 0.01
    # Points that are not Integers are in a Mat.
    assert_in_delta 0.5, f32([[0, 0], [1, 0], [0, 1]]).contour_area
  end

  def test_geometry_on_matrices
    from = f32([[0, 0], [1, 0], [1, 1], [0, 1]])
    to = f32([[0, 0], [2, 0], [2, 2], [0, 2]])
    matrix = from.get_perspective_transform(to)
    assert_equal [[2.0, 0.0, 0.0], [0.0, 2.0, 0.0], [0.0, 0.0, 1.0]], matrix.to_a
    turned = Mat.new(20, 30).warp_affine(Mat.rotation_matrix2d([5, 5], 90, 1), [7, 8])
    assert_equal [8, 7], turned.shape
    assert_equal [[1.0], [2.0]], f64([[2, 0], [0, 2]]).solve(f64([[2], [4]])).to_a
    assert_raises(Error) { f64([[1, 1], [1, 1]]).solve(f64([[1], [2]])) }
  end

  def test_camera_geometry
    camera = f64([[500, 0, 320], [0, 500, 240], [0, 0, 1]])
    rotation = f64([[0.1], [-0.2], [0.05]])
    translation = f64([[0.3], [0.1], [0.2]])
    random = Random.new(1)
    points = f64(Array.new(30) { [random.rand(-1.0..1), random.rand(-1.0..1), random.rand(4.0..6)] })
    zero = f64([[0], [0], [0]])
    left = points.project_points(zero, zero, camera, nil).image_points
    right = points.project_points(rotation, translation, camera, nil).image_points

    pose = points.solve_pnp(right, camera, nil)
    rotation.to_a.flatten.zip(pose.rvec.to_a.flatten) { |a, b| assert_in_delta a, b, 1e-4 }
    translation.to_a.flatten.zip(pose.tvec.to_a.flatten) { |a, b| assert_in_delta a, b, 1e-4 }

    essential = left.find_essential_mat(right, camera)
    found = essential.matrix.recover_pose(left, right, camera, essential.mask)
    assert_equal 30, found.inlier_count
    rotation.rodrigues.rotation.to_a.flatten.zip(found.r.to_a.flatten) { |a, b| assert_in_delta a, b, 1e-3 }
    assert_in_delta 1, found.t.norm

    fundamental = left.find_fundamental_mat(right, FM_8POINT).matrix
    assert_equal [3, 3], fundamental.shape
    assert_equal 30, left.compute_correspond_epilines(1, fundamental).to_a.flatten.size / 3
    normalized = left.undistort_points(camera, nil)
    assert_in_delta points.to_a[0][0] / points.to_a[0][2], normalized.to_a.flatten.first, 1e-6
    maps = camera.init_undistort_rectify_map(nil, nil, camera, [9, 8], CV_32FC1)
    assert_equal [[8, 9], [8, 9]], [maps.map1, maps.map2].map(&:shape)
  end

  def test_planar_geometry
    from = Array.new(20) { |i| [(i * 7) % 50, (i * i) % 37].map(&:to_f) }
    to = from.map { |x, y| [(2 * x) + 3, (2 * y) - 1] }
    expected = [[2, 0, 3], [0, 2, -1], [0, 0, 1]]
    homography = f32(from).find_homography(f32(to), RANSAC)
    homography.matrix.to_a.flatten.zip(expected.flatten) { |a, b| assert_in_delta b, a, 1e-3 }
    assert_equal 20, homography.mask.count_non_zero
    affine = f32(from).estimate_affine2d(f32(to)).matrix
    affine.to_a.flatten.zip(expected.first(2).flatten) { |a, b| assert_in_delta b, a, 1e-3 }
    assert_equal [[0.5, 0.0, -1.5], [0.0, 0.5, 0.5]], f64(expected.first(2)).invert_affine_transform.to_a
  end

  def test_images_with_special_shapes
    m = Mat.new(20, 20).rectangle([5, 5], [14, 14], 200, FILLED)
    table = Mat.from_array([(0..255).map { |v| 255 - v }], CV_8UC1)
    assert_equal [[255], [55]], [m.lut(table)[0, 0], m.lut(table)[9, 9]]
    found = m.connected_components_with_stats
    assert_equal [2, [1]], [found.components.size, found.labels[9, 9]]
    assert_equal ConnectedComponent.new(Rect.new(5, 5, 10, 10), 100, Point.new(9.5, 9.5)), found.components[1]
    markers = Mat.new(20, 20, CV_32SC1).line([2, 2], [3, 2], 1).line([9, 9], [10, 9], 2)
    assert_same markers, Mat.merge([m, m, m]).watershed(markers)
    assert_equal [[1], [2]], [markers[2, 2], markers[12, 12]]
    smoothed = m.sep_filter2d(-1, Mat.gaussian_kernel(3, 1), Mat.gaussian_kernel(3, 1))
    assert_in_delta m.gaussian_blur([3, 3], 1)[5, 5].first, smoothed[5, 5].first, 1 # rounding differs
    assert_equal [[19.0, 22.0], [43.0, 50.0]], f64([[1, 2], [3, 4]]).gemm(f64([[5, 6], [7, 8]]), 1, nil, 0).to_a
    values = f64([[2, 0], [0, 3]]).eigen.eigenvalues
    assert_equal [3.0, 2.0], values.to_a.flatten
  end

  def test_modified_arguments
    mask = Mat.new(6, 6)
    image = Mat.new(4, 4)
    filled = image.flood_fill(mask, [0, 0], 7)
    assert_equal [16, Rect.new(0, 0, 4, 4), [7]], [filled.area, filled.rect, image[3, 3]]
    assert_same mask, filled.mask
    assert_equal [1], mask[1, 1]
    assert_raises(FrozenError) { image.flood_fill(mask.freeze, [0, 0], 7) }
    groups = f32([[1], [2], [10], [11]])
             .kmeans(2, nil, [TERM_CRITERIA_EPS | TERM_CRITERIA_MAX_ITER, 10, 0.1], 3, KMEANS_PP_CENTERS)
    assert_equal 2, groups.labels.to_a.flatten.uniq.size
    assert_equal [1.5, 10.5], groups.centers.to_a.flatten.sort
  end

  def test_results_do_not_share_pixels
    m = Mat.from_array([[1, 2, 3, 4]], CV_8UC1)
    m.reshape([2, 2]).set_identity
    assert_equal [[1, 2, 3, 4]], m.to_a
  end

  def test_images_in_memory
    bytes = color.imencode(".png", [IMWRITE_PNG_COMPRESSION, 9])
    assert_equal [String, Encoding::BINARY], [bytes.class, bytes.encoding]
    assert_equal color.to_a, Mat.imdecode(bytes, IMREAD_COLOR).to_a
    pages = Mat.imencodemulti(".tiff", [color, color.flip(1)])
    assert_equal [color.to_a, color.flip(1).to_a], Mat.imdecodemulti(pages, IMREAD_COLOR).map(&:to_a)
    assert_equal [color.flip(1).to_a], Mat.imdecodemulti(pages, IMREAD_COLOR, 1..1).map(&:to_a)
  end

  # Intel IPP read outside the image, or never finished.
  def test_warps_survive_extreme_coordinates
    before = IPP.use_ipp?
    m = Mat.new(40, 40, CV_32FC1)
    [Float::NAN, Float::INFINITY, -1e30, 3e9].each do |value|
      map = f32(Array.new(40) { Array.new(40, value) })
      [BORDER_CONSTANT, BORDER_REPLICATE].product([INTER_NEAREST, INTER_LINEAR, INTER_LANCZOS4]) do |border, method|
        assert_equal [40, 40], m.remap(map, map, method, border).shape
      end
    end
    matrix = f64([[-2.0, 5.0, 5.5], [0.0, -1.0, 45.91131946960019]])
    assert_equal [10, 18], Mat.new(25, 24, CV_16UC1).warp_affine(matrix, [18, 10], 1, 1).shape
    assert_equal before, IPP.use_ipp?
  end

  def test_remap_with_the_same_map_twice
    image = f32(Array.new(40) { |y| Array.new(40) { |x| (y * 40) + x } })
    map = f32(Array.new(40) { Array.new(40) { |x| x } })
    [INTER_NEAREST, INTER_LINEAR].each do |method|
      assert_equal Array.new(40) { |x| x * 41.0 }, image.remap(map, map, method).to_a[3]
    end
  end

  def test_undistort_points_always_finishes
    camera = Mat.from_array([[50, 0, 20], [0, 50, 20], [0, 0, 1]], CV_64FC1)
    points = Mat.from_array([[[25, 20]], [[60, 80]]], CV_32FC2)
    assert_equal [2, 1], points.undistort_image_points(camera, [0, 0, 2, 0.5], [TERM_CRITERIA_EPS, 0, 0]).shape
  end

  # Each of these crashed OpenCV 5.1.0, or never finished.
  def test_dangerous_arguments_raise
    huge = Contour.new([[0, 0], [5, -(2**31)], [9, 9]])
    m = Mat.new(9, 9)
    float = Mat.new(9, 9, CV_32FC1)
    cyclic = Mat.from_array([[[-1, -1, 0, 0]]], CV_32SC4)
    [
      -> { m.gaussian_blur([0, 0], 1e308) }, -> { m.gaussian_blur([0, 0], 1e6) },
      -> { m.gaussian_blur([0, 0], Float::NAN) }, -> { m.bilateral_filter(0, 3, Float::NAN) },
      -> { m.fill_poly([huge], 1) }, -> { m.fill_convex_poly(huge, 1) }, -> { m.draw_contours([huge], -1, 1, FILLED) },
      -> { huge.min_enclosing_triangle }, -> { float.corner_harris(-(2**31), 3, 0.5) },
      -> { m.good_features_to_track(3, 0.5, Float::INFINITY) }, -> { GFTTDetector.new(3, 0.5, 1e10) },
      -> { f32([[1, Float::NAN, 2]]).bilateral_filter(5, 1, 1, BORDER_WRAP) },
      -> { f32([[1, Float::INFINITY, 2]]).bilateral_filter(5, 1, 1, BORDER_WRAP) },
      -> { Mat.gabor_kernel([0, 0], 1e308, 3, 1, 1) }, -> { float.blur([5, 5], [7, 25]) },
      -> { m.laplacian(CV_16FC1) }, -> { RbCV.border_interpolate(-300, 0, BORDER_REFLECT) },
      -> { m.rect_sub_pix([5, 1], [-(2**31), 99]) }, -> { m.hough_lines_p(100, 0.5, 1) },
      -> { float.optimal_new_camera_matrix(nil, [5, 5], 1) },
      -> { m.draw_contours([[[1, 1]]], 0, 255, 1, 8, cyclic) }, -> { m.draw_contours([[[1, 1]]], 0, 255, 1, 8, m) },
      -> { float.kmeans(2, nil, [TERM_CRITERIA_EPS, 5, Float::INFINITY], 1, 0) },
      -> { m.warp_polar([-1, 7], [1, 1], 0.5, 1) }, -> { m.circle([1, 1], (2**31) - 1, 255, FILLED) },
      -> { float.remap(float, float, INTER_LINEAR, 6) }, -> { m.warp_affine(float, [5, 5], border_mode: 6) },
      -> { Mat.calc_hist([nil], [0], nil, [2], [0, 1]) },
      -> { Contour.new([[0, 0], [9, 0], [9, 9], [0, 9], [-3, 5]]).min_enclosing_convex_polygon(3) }
    ].each_with_index { |f, i| assert_raises(ArgumentError, "case #{i}", &f) }
  end
end
