# frozen_string_literal: true

require "test_helper"
require_relative "fuzz_usual"

# RbCV::Detail, the parts of Stitcher.
class TestStitching < Minitest::Test
  include RbCV

  # Two parts of a picture; the second one begins 200 pixels further to the right.
  def self.images = @images ||= FuzzUsual.stitched
  def self.features = @features ||= Detail.compute_image_features(SIFT.new, images)
  def self.matches = @matches ||= Detail::BestOf2NearestMatcher.new.apply(features)

  def images = self.class.images
  def features = self.class.features
  def matches = self.class.matches
  def corners = [[0, 0], [200, 0]]
  def sizes = [Size.new(400, 400)] * 2
  def masks = Array.new(2) { Mat.new(400, 400).add(255) }

  def test_features
    assert_equal [Size.new(400, 400)] * 2, features.map(&:img_size)
    assert_equal features.first.keypoints.size, features.first.descriptors.rows
    single = Detail.compute_image_features(SIFT.new, images.first)
    assert_equal features.first.keypoints, single.keypoints
  end

  def test_matches
    assert_equal([[-1, -1], [0, 1], [1, 0], [-1, -1]], matches.map { |m| [m.src_img_idx, m.dst_img_idx] })
    assert_operator matches[1].num_inliers, :>, 100
    assert_in_delta(-200, matches[1].h[2, 0].first, 1)
    assert_in_delta(200, matches[2].h[2, 0].first, 1)
    # OpenCV chooses points at random.
    assert_in_delta matches[1].num_inliers, Detail::BestOf2NearestMatcher.new.apply(*features).num_inliers, 20
  end

  def test_masks_choose_the_pairs
    none = Detail::BestOf2NearestMatcher.new.apply(features, Mat.new(2, 2))

    assert_equal [0] * 4, none.map(&:num_inliers)
    assert_raises(ArgumentError) { Detail::BestOf2NearestMatcher.new.apply(features, Mat.new(1, 2)) }
  end

  def test_graph
    # OpenCV does not trust images that are as similar as these.
    assert_equal [0], Detail.leave_biggest_component(features, matches, 1.0)
    assert_equal [0, 1], Detail.leave_biggest_component(features, matches, 0)
    assert_includes Detail.matches_graph_as_string(%w[a.png b.png], matches, 0), '"a.png" -- "b.png"'
    assert_raises(ArgumentError) { Detail.leave_biggest_component(features, [], 1.0) }
    assert_raises(ArgumentError) { Detail.matches_graph_as_string(%w[a b c], matches, 1.0) }
  end

  def test_affine_cameras
    matches = Detail::AffineBestOf2NearestMatcher.new.apply(features)
    cameras = Detail::AffineBasedEstimator.new.apply(features, matches)

    assert_in_delta(-200, cameras.last.r[2, 0].first, 1)

    cameras.each { |camera| camera.r = camera.r.add(0, nil, CV_32FC1) }
    adjuster = Detail::BundleAdjusterAffinePartial.new
    adjuster.conf_thresh = 0.1
    adjusted = adjuster.apply(features, matches, cameras)

    assert_in_delta(-200, adjusted.last.r[2, 0].first, 1)
    assert_raises(ArgumentError) { adjuster.apply(features, matches, cameras.first(1)) }
    assert_raises(ArgumentError) { adjuster.apply(features, matches) }
  end

  def test_rotating_cameras
    cameras = Detail::HomographyBasedEstimator.new.apply(features, matches)

    assert_equal [200.0, 200.0], [cameras[0].ppx, cameras[0].ppy]
    assert_in_delta cameras[0].focal, cameras[0].k[0, 0].first
    assert_raises(ArgumentError) { Detail::HomographyBasedEstimator.new.apply(features.first(1), matches.first(1)) }

    adjuster = Detail::BundleAdjusterRay.new

    assert_raises(ArgumentError) { adjuster.apply(features, matches, cameras) } # OpenCV needs CV_32FC1 here

    cameras.each { |camera| camera.r = camera.r.add(0, nil, CV_32FC1) }

    assert_raises(RbCV::Error) { adjuster.apply(features, matches, cameras) } # not reliable enough
    assert_equal 2, Detail.wave_correct(cameras.map(&:r), Detail::WAVE_CORRECT_HORIZ).size
  end

  def test_stitcher_returns_cameras
    stitcher = Stitcher.new(Stitcher::SCANS)
    stitcher.stitch(images)

    assert_in_delta 200, stitcher.cameras.map { |camera| camera.r[2, 0].first.abs }.max, 2
  end

  def test_exposure
    dark = [images.first, images.last.convert_scale_abs(0.5)]
    { Detail::GainCompensator => [1, 1], Detail::ChannelsCompensator => [4, 1],
      Detail::BlocksGainCompensator => [13, 13], Detail::BlocksChannelsCompensator => [13, 13] }.each do |owner, shape|
      compensator = owner.new

      assert_raises(ArgumentError) { compensator.apply(0, corners[0], dark[0], masks[0]) }
      compensator.feed(corners, dark, masks)
      before = dark.map { |image| image.mean[0] }
      after = dark.each_with_index.map { |image, i| compensator.apply(i, corners[i], image, masks[i]).mean[0] }

      assert_operator (after[0] - after[1]).abs, :<, (before[0] - before[1]).abs * 0.8
      assert_equal shape, compensator.mat_gains.first.shape.first(2)
      assert_equal(before, dark.map { |image| image.mean[0] })
      assert_raises(ArgumentError) { compensator.apply(2, corners[0], dark[0], masks[0]) }
    end
  end

  def test_exposure_checks_its_arguments
    compensator = Detail::GainCompensator.new

    assert_raises(ArgumentError) { compensator.feed(corners, images, masks.first(1)) }
    assert_raises(ArgumentError) { compensator.feed(corners.first(1), images, masks) }
    assert_raises(ArgumentError) { compensator.feed(corners, images, [Mat.new(3, 3)] * 2) }
    assert_raises(ArgumentError) { Detail::BlocksGainCompensator.new(0, 5) }
  end

  def test_seams
    floats = images.map { |image| image.add(0, nil, CV_32FC3) }
    [Detail::SeamFinder.create_default(Detail::SeamFinder::VORONOI_SEAM), Detail::DpSeamFinder.new("COLOR"),
     Detail::GraphCutSeamFinder.new("COST_COLOR")].each do |finder|
      given = masks
      seams = finder.find(floats, corners, given)

      # Every place now belongs to one image.
      assert_in_delta 600 * 400, seams.sum(&:count_non_zero), 1000
      assert_equal 400 * 400, given.first.count_non_zero
      assert_raises(ArgumentError) { finder.find(floats, corners, [Mat.new(3, 3)] * 2) }
    end
    assert_raises(ArgumentError) { Detail::GraphCutSeamFinder.new("COST_COLOR").find(images, corners, masks) }
  end

  def test_blenders
    parts = images.map { |image| image.add(0, nil, CV_16SC3) }
    whole = FuzzUsual.texture(600, 400, detail: 50).cvt_color(COLOR_GRAY2BGR)
    [Detail::Blender.create_default(Detail::Blender::NO), Detail::FeatherBlender.new,
     Detail::MultiBandBlender.new].each do |blender|
      assert_raises(RbCV::Error) { blender.feed(parts[0], masks[0], corners[0]) }
      blender.prepare(corners, sizes)
      2.times { |i| blender.feed(parts[i], masks[i], corners[i]) }

      assert_raises(ArgumentError) { blender.feed(parts[0], masks[0], [400, 0]) }
      blended = blender.blend

      assert_equal [400, 600], blended.mask.shape.first(2)
      assert_equal 600 * 400, blended.mask.count_non_zero
      assert_operator blended.image.convert_scale_abs.absdiff(whole).mean[0], :<, 3
      assert_raises(RbCV::Error) { blender.blend }
    end
  end

  def test_weight_maps
    weights = Detail::FeatherBlender.new.create_weight_maps(masks, corners)

    assert_equal Rect.new(0, 0, 600, 400), weights.roi
    assert_in_delta 1, weights.weight_maps[0][300, 200].first + weights.weight_maps[1][100, 200].first, 1e-5
  end

  def test_pyramid
    image = images.first.add(0, nil, CV_16SC3)
    before = image.to_binary
    pyramid = image.create_laplace_pyr(2)

    assert_equal([400, 200, 100], pyramid.map(&:rows))
    assert_equal before, image.to_binary
    assert_equal before, Detail.restore_image_from_laplace_pyr(pyramid).first.to_binary
  end

  def test_timelapser
    part = images.last.add(0, nil, CV_16SC3)
    { Detail::Timelapser::AS_IS => [400, 600], Detail::Timelapser::CROP => [400, 200] }.each do |kind, shape|
      lapse = Detail::Timelapser.create_default(kind)

      assert_raises(RbCV::Error) { lapse.process(part, masks[1], corners[1]) }
      lapse.prepare(corners, sizes)
      lapse.process(part, masks[1], corners[1])

      assert_equal shape, lapse.dst.shape.first(2)
      assert_equal part.crop(0, 0, 200, 400).to_binary,
                   lapse.dst.crop(shape[1] == 600 ? 200 : 0, 0, 200, 400).to_binary
    end
  end

  def test_places
    assert_equal Rect.new(0, 0, 600, 400), Detail.result_roi(corners, sizes)
    assert_equal Rect.new(0, 0, 600, 400), Detail.result_roi(corners, images)
    assert_equal Rect.new(200, 0, 200, 400), Detail.result_roi_intersection(corners, sizes)
    assert_equal Point.new(0, 0), Detail.result_tl(corners)
    assert_equal Rect.new(5, 5, 5, 5), Detail.overlap_roi([0, 0], [5, 5], [10, 10], [10, 10])
    assert_nil Detail.overlap_roi([0, 0], [50, 5], [10, 10], [10, 10])
    assert_raises(ArgumentError) { Detail.result_roi([], []) }
    assert_raises(ArgumentError) { Detail.result_tl([]) }
  end
end
