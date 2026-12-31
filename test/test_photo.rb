# frozen_string_literal: true

require_relative "test_helper"
require_relative "fuzz_usual"

class TestPhoto < Minitest::Test
  include RbCV
  include FuzzUsual

  def spot = Mat.new(60, 80).circle([40, 30], 12, 255, FILLED)

  def test_inpaint
    painted = Mat.new(60, 80, CV_8UC3).rectangle([0, 0], [80, 60], [30, 120, 200], FILLED)
    damaged = painted.clone.circle([40, 30], 10, [200, 50, 50], FILLED)

    repaired = damaged.inpaint(spot, 3, INPAINT_TELEA)[40, 30]
    repaired.zip([30, 120, 200]) { |got, want| assert_in_delta want, got, 5 }
  end

  def test_denoising
    noisy = Mat.new(60, 80).add(100).rectangle([20, 20], [20, 20], 140, FILLED)

    assert_operator noisy.fast_nl_means_denoising(30)[20, 20].first, :<, 140
    assert_equal [60, 80], Mat.fast_nl_means_denoising_multi([noisy] * 3, 1, 3).shape
    assert_raises(ArgumentError) { Mat.fast_nl_means_denoising_multi([noisy] * 3, (2**31) - 1, 3) }
    assert_equal [60, 80], Mat.denoise_tvl1([noisy, noisy]).shape
  end

  # OpenCV writes to its mask.
  def test_cloning_leaves_the_mask_alone
    full = Mat.new(60, 80).add(255)
    before = full.to_binary
    copy = color.seamless_clone(Mat.new(100, 100, CV_8UC3), full, [50, 50], NORMAL_CLONE)
    color.color_change(full)
    color.illumination_change(full)
    color.texture_flattening(full)

    assert_equal [100, 100], copy.shape
    assert_equal before, full.to_binary
  end

  def test_cloning_with_wrong_arguments
    page = Mat.new(100, 100, CV_8UC3)

    assert_raises(ArgumentError) { color.seamless_clone(page, spot, [(2**31) - 1, 5], NORMAL_CLONE) }
    assert_raises(ArgumentError) { color.seamless_clone(page, Mat.new(5, 5), [50, 50], NORMAL_CLONE) }
    assert_raises(ArgumentError) { texture.illumination_change(spot) }
  end

  def test_high_dynamic_range
    response = CalibrateDebevec.new.process(exposures, times)
    hdr = MergeDebevec.new.process(exposures, times, response)

    assert_equal [[60, 80], CV_32FC3], [hdr.shape, hdr.type]
    [Tonemap.new(2.2), TonemapReinhard.new, TonemapDrago.new, TonemapMantiuk.new, MergeMertens.new].each do |step|
      result = step.is_a?(MergeMertens) ? step.process(exposures) : step.process(hdr)

      assert_equal [60, 80], result.shape
    end
  end

  def test_robertson
    calibrate = CalibrateRobertson.new

    assert_equal [256, 1], calibrate.process(exposures, times).shape
    assert_raises(ArgumentError) { calibrate.process([texture] * 3, times) }
  end

  def test_align
    still = texture(300, 200)
    aligner = AlignMTB.new
    moved = aligner.shift_mat(still, [3, 2])

    assert_equal Point.new(-3, -2), aligner.calculate_shift(still, moved)
    images = [still, moved].map { |image| image.cvt_color(COLOR_GRAY2BGR) }
    assert_equal 2, aligner.process(images).map(&:shape).uniq.first.size
    assert_raises(ArgumentError) { aligner.process([]) }
    aligner.max_bits = 0
    assert_raises(ArgumentError) { aligner.calculate_shift(still, moved) }
  end

  def test_color_correction
    colors = floats(Array.new(24) { |i| [[i / 24.0, (i * 7 % 24) / 24.0, (i * 5 % 24) / 24.0]] }, CV_64FC3)
    model = CCM::ColorCorrectionModel.new(colors, CCM::COLORCHECKER_MACBETH)

    assert_equal [3, 3], model.compute.shape
    assert_equal [60, 80], model.correct_image(color).shape
  end

  def test_scissors
    contour = scissors.contour([50, 30])

    assert_instance_of Contour, contour
    assert_equal [[30, 30], [50, 30]], [contour.to_a.first.to_a, contour.to_a.last.to_a]
    assert_raises(ArgumentError) { scissors.build_map([500, 1]) }
    assert_raises(ArgumentError) { scissors.contour([-1, 1]) }
  end
end
