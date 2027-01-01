# frozen_string_literal: true

require_relative "test_helper"
require_relative "fuzz_usual"

# The modules calib and stereo.
class TestCalibration < Minitest::Test
  include RbCV
  include FuzzUsual

  def test_calibrate_camera
    result = RbCV.calibrate_camera([grid] * 3, views, [80, 60], nil, nil, CALIB_FIX_K3)

    assert_in_delta 0, result.rms, 0.01
    result.camera_matrix.to_a.flatten.zip(camera.to_a.flatten) { |got, want| assert_in_delta want, got, 0.5 }
    assert_equal 3, result.rvecs.size
  end

  def test_a_given_camera_matrix_is_modified
    given = camera
    result = RbCV.calibrate_camera([grid] * 3, views, [80, 60], given, nil)

    assert_same given, result.camera_matrix
    assert_raises(FrozenError) { RbCV.calibrate_camera([grid] * 3, views, [80, 60], camera.freeze, nil) }
  end

  def test_stereo_calibrate
    lens = [camera, distortion]
    result = RbCV.stereo_calibrate([grid] * 3, views, views, *lens, *lens, [80, 60])

    assert_in_delta 0, result.rms, 0.01
    assert_in_delta 0, result.t.norm, 0.01
  end

  def test_criteria_without_a_limit_end
    result = RbCV.fisheye_calibrate([grid] * 3, views, [80, 60], camera, distortion, 1, [8, 0, 0.1])

    assert_equal 3, result.rvecs.size
  rescue RbCV::Error
    pass
  end

  def test_chessboard
    corners = chessboard.find_chessboard_corners([5, 4])

    assert_equal 40, corners.to_a.flatten.size
    assert chessboard.chessboard?([5, 4])
    assert_nil Mat.new(100, 100).find_chessboard_corners([5, 4])
    # On ARM, OpenCV read outside the image.
    outside = Mat.from_array([[[1e10, 5]]], CV_32FC2)
    assert_raises(ArgumentError) { chessboard.find4_quad_corner_subpix(outside, [3, 3]) }
    drawing = color
    assert_same drawing, drawing.draw_chessboard_corners([5, 4], corners, true)
  end

  def test_circles
    page = Mat.new(300, 400).rectangle([0, 0], [400, 300], 255, FILLED)
    4.times { |y| 5.times { |x| page.circle([50 + (x * 60), 50 + (y * 60)], 15, 0, FILLED) } }

    assert_equal 40, page.find_circles_grid([5, 4]).to_a.flatten.size
    assert_nil Mat.new(100, 100).find_circles_grid([5, 4])
    assert_raises(ArgumentError) { page.find_circles_grid([1, 1]) } # used to crash
  end

  def test_disparity
    left = texture(300, 200)
    right = left.warp_affine(floats([[1, 0, -8], [0, 1, 0]]), [300, 200])

    # In sixteenths of a pixel.
    assert_in_delta 128, StereoBM.new(16, 15).compute(left, right)[150, 100].first, 4
    assert_in_delta 128, StereoSGBM.new(0, 16, 5).compute(left, right)[150, 100].first, 4
  end

  def test_stereo_rectify
    maps = Mat.stereo_rectify(camera, distortion, camera, distortion, [80, 60], identity(3), vector(-1, 0, 0))

    assert_equal [[3, 3], [3, 3], [3, 4], [3, 4], [4, 4]], [maps.r1, maps.r2, maps.p1, maps.p2, maps.q].map(&:shape)
  end

  def test_arguments_that_crash_opencv
    assert_raises(ArgumentError) do
      Mat.stereo_rectify(Mat.new, distortion, camera, distortion, [80, 60], identity(3), vector(-1, 0, 0))
    end
    assert_raises(ArgumentError) { texture.stereo_rectify_uncalibrated(texture, Mat.new(3, 1), [80, 60]) }
    assert_raises(ArgumentError) do
      RbCV.calibrate_multiview([grid] * 3, [views, []], [[80, 60]] * 2, Mat.new(2, 3), Mat.new(2, 1), [], [], [], [])
    end
  end
end
