# frozen_string_literal: true

require_relative "test_helper"
require_relative "fuzz_usual"

# The module video: motion, tracking and background.
class TestMotion < Minitest::Test
  include RbCV
  include FuzzUsual

  def still = @still ||= texture(300, 200)
  def moved = @moved ||= still.warp_affine(floats([[1, 0, 3], [0, 1, 2]]), [300, 200])

  def assert_flow(flow)
    flow[150, 100].zip([3, 2]) { |got, want| assert_in_delta want, got, 0.2 }
  end

  def test_dense_optical_flow
    assert_flow still.calc_optical_flow_farneback(moved, nil, 0.5, 3, 15, 3, 5, 1.2, 0)
    assert_flow FarnebackOpticalFlow.new.calc(still, moved, nil)
    assert_flow DISOpticalFlow.new(DISOpticalFlow::PRESET_MEDIUM).calc(still, moved, nil)
  end

  def test_sparse_optical_flow
    points = floats([[[100, 100]], [[150, 80]]], CV_32FC2)
    found = still.calc_optical_flow_pyr_lk(moved, points, nil)

    assert_equal [1, 1], found.status.to_a.flatten
    found.next_pts.to_a.flatten.zip([103, 102, 153, 82]) { |got, want| assert_in_delta want, got, 0.2 }
  end

  def test_out_of_range_farneback
    assert_raises(ArgumentError) { still.calc_optical_flow_farneback(moved, nil, 0.5, 3, 15, 3, -1, 1.2, 0) }
    assert_raises(ArgumentError) { FarnebackOpticalFlow.new.poly_n = 0 }
  end

  def test_images_too_small_for_optical_flow
    flat = texture(40, 14)
    flow = DISOpticalFlow.new

    assert_raises(ArgumentError) { flow.calc(flat, flat, nil) }
    assert_equal [60, 80], flow.calc(texture, texture, nil).shape
    assert_equal [100, 1000], flow.calc(texture(1000, 100), texture(1000, 100), nil).shape
  end

  def test_patches_of_optical_flow
    flow = DISOpticalFlow.new
    flow.patch_stride = flow.patch_size + 1

    assert_raises(ArgumentError) { flow.calc(texture, texture, nil) }
  end

  # OpenCV crashes here: it frees objects that calc needs.
  def test_optical_flow_after_collect_garbage
    flow = DISOpticalFlow.new
    flow.variational_refinement_alpha = 3
    expected = flow.calc(still, moved, nil).to_a

    assert_same flow, flow.collect_garbage
    assert_equal 3, flow.variational_refinement_alpha
    assert_equal expected, flow.calc(still, moved, nil).to_a
  end

  def test_ecc
    found = moved.find_transform_ecc(still, identity(3, CV_32FC1).crop(0, 0, 3, 2), MOTION_TRANSLATION)

    assert_operator found.correlation, :>, 0.99
    assert_in_delta(-3, found.warp_matrix[2, 0].first, 0.05)
    assert_raises(ArgumentError) { moved.find_transform_ecc_multi_scale(still, nil, ECCParameters.new(nlevels: 0)) }
  end

  def test_kalman_filter
    filter = KalmanFilter.new(2, 1)
    filter.transition_matrix = floats([[1, 1], [0, 1]])
    filter.measurement_matrix = floats([[1, 0]])
    filter.process_noise_cov = floats([[1e-4, 0], [0, 1e-4]])
    filter.measurement_noise_cov = floats([[0.01]])
    filter.error_cov_post = identity(2, CV_32FC1)
    20.times { |i| filter.predict && filter.correct(floats([[i * 2]])) }

    assert_in_delta 40, filter.predict[0, 0].first, 0.1
  end

  def test_background
    [BackgroundSubtractorMOG2, BackgroundSubtractorKNN].each do |type|
      subtractor = type.new(detect_shadows: false)
      assert_raises(RbCV::Error) { subtractor.background_image }
      10.times { subtractor.apply(Mat.new(50, 50)) }
      frame = Mat.new(50, 50).rectangle([10, 10], [19, 19], 200, FILLED)

      assert_equal 100, subtractor.apply(frame).count_non_zero
      assert_equal 0, subtractor.background_image.count_non_zero
    end
  end

  def test_background_with_a_broken_model
    subtractor = BackgroundSubtractorMOG2.new
    subtractor.apply(texture)
    subtractor.n_mixtures = -5
    assert_raises(ArgumentError) { subtractor.apply(texture) }
    subtractor.n_mixtures = 20

    assert_equal [60, 80], subtractor.apply(texture).shape
  end

  def test_tracker
    tracker = TrackerMIL.new
    assert_raises(RbCV::Error) { tracker.update(moved) }
    tracker.init(still, [100, 80, 40, 40])
    box = tracker.update(moved)

    box.to_a.zip([103, 82, 40, 40]) { |got, want| assert_in_delta want, got, 2 }
    assert_raises(ArgumentError) { tracker.update(Mat.new(10, 10)) }
  end

  def test_mean_shift
    probability = Mat.new(100, 100).rectangle([40, 40], [60, 60], 255, FILLED)
    window = probability.mean_shift([30, 30, 30, 30], [3, 20, 1]).window

    assert_in_delta 35, window.x, 1
  end
end
