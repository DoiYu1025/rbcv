# frozen_string_literal: true

require_relative "test_helper"
require_relative "fuzz_usual"
require "tmpdir"

# The modules ptcloud and stitching.
class TestPointCloud < Minitest::Test
  include RbCV
  include FuzzUsual

  def scattered(size)
    random = Random.new(1)
    floats(Array.new(200) { [Array.new(3) { random.rand * size }] } + [[[size * 5] * 3]], CV_32FC3)
  end

  def distance(point, other) = point.zip(other).sum { |a, b| (a - b)**2 }

  def test_files
    Dir.mktmpdir do |dir|
      cloud.save_point_cloud("#{dir}/a.ply", ups)
      read = Mat.load_point_cloud("#{dir}/a.ply")

      assert_equal(cloud.to_a.flatten.map { |v| v.round(4) }, read.vertices.to_a.flatten.map { |v| v.round(4) })
      assert_equal [0.0, 0.0, 1.0], read.normals.to_a.flatten.first(3)
      assert_raises(ArgumentError) { cloud.save_point_cloud("#{dir}/a.xyz") }
      assert_raises(RbCV::Error) { cloud.save_point_cloud("#{dir}/missing/a.ply") }
      assert_raises(RbCV::Error) { Mat.load_point_cloud("#{dir}/missing.ply") }
    end
  end

  # OpenCV never returns for a cloud between 0.25 and 0.5 wide.
  def test_outliers_of_clouds_of_any_size
    [0.001, 0.08, 1.0, 1e4].each do |size|
      points = scattered(size)
      before = points.to_a
      kept = points.remove_radius_outliers(size * 0.4, 3)

      assert_equal (0...200).to_a, kept.kept_indices.to_a.flatten
      assert_equal before.first(200).flatten, kept.output_cloud.to_a.flatten
      refute_includes points.remove_statistical_outliers.kept_indices.to_a.flatten, 200
      assert_equal before, points.to_a
    end
  end

  def test_points_that_are_no_numbers
    points = floats([[[0, 0, 0]], [[1, Float::NAN, 0]], [[1, 1, 1]]], CV_32FC3)

    assert_raises(ArgumentError) { points.remove_statistical_outliers }
    assert_raises(ArgumentError) { points.estimate_median_spacing }
    assert_raises(ArgumentError) { Octree.create_with_resolution(0.1, points) }
  end

  def test_octree
    points = scattered(3)
    list = points.to_a.flatten(1)
    tree = Octree.create_with_resolution(0.1, points)
    query = [1.5, 1.5, 1.5]
    nearest = list.sort_by { |point| distance(point, query) }.first(3)

    assert_equal nearest, tree.knn_search(query, 3).points.to_a.flatten.each_slice(3).to_a
    assert_equal list.count { |point| distance(point, query) <= 1 }, tree.radius_nn_search(query, 1.0).count
  end

  def test_octree_limits
    tree = Octree.create_with_resolution(0.1, cloud)

    assert_raises(ArgumentError) { Octree.create_with_resolution(30, cloud) }
    assert_raises(ArgumentError) { tree.knn_search([0, 0, Float::INFINITY], 1) }
    assert_raises(ArgumentError) { tree.insert_point([Float::NAN, 0, 0]) }
    tree.clear
    assert_raises(RbCV::Error) { tree.knn_search([0, 0, 0], 1) }
    assert_raises(RbCV::Error) { tree.insert_point([0, 0, 0]) }
  end

  def test_depth
    points = Mat.new(60, 80, CV_32FC1).add(2.0).depth_to3d(camera(CV_32FC1))

    points[49, 39].first(3).zip([0.2, 0.2, 2]) { |got, want| assert_in_delta want, got, 1e-5 }
  end

  def test_volume
    volume(VOLUME_TYPE_TSDF).fetch_points_normals => { points:, normals: }

    refute_predicate points, :empty?
    assert_equal points.shape, normals.shape
  end

  def test_volume_rejects_infinity
    volume = Volume.new(RbCV::VOLUME_TYPE_COLOR_TSDF)
    points = Mat.from_array([[[Float::NAN, 0, 0, 0]]], CV_32FC4)

    assert_equal [1, 1], volume.fetch_normals(points).shape
    points = Mat.from_array([[[Float::INFINITY, 0, 0, 0]]], CV_32FC4)
    assert_raises(ArgumentError) { volume.fetch_normals(points) } # used to read outside of the volume
    assert_raises(ArgumentError) { volume.raycast(Mat.new(4, 4, CV_32FC1).add(Float::NAN)) }
  end

  def test_rasterize
    vertices, indices = triangle
    view = floats([[1, 0, 0, 0], [0, 1, 0, 0], [0, 0, 1, -3], [0, 0, 0, 1]])
    depths = vertices.triangle_rasterize_depth(indices, Mat.new(50, 50, CV_32FC1).add(10.0), view, 1.0, 0.1, 10.0)

    assert_in_delta 3, depths[25, 25].first, 0.01
    assert_in_delta 10, depths[0, 0].first, 0.01
  end

  def test_stitcher
    stitcher = Stitcher.new(Stitcher::SCANS)
    assert_raises(RbCV::Error) { stitcher.compose_panorama }
    panorama = stitcher.stitch(stitched)

    assert_in_delta 400, panorama.rows, 3
    assert_in_delta 600, panorama.cols, 3
    assert_raises(RbCV::Error) { stitcher.stitch([Mat.new(50, 50, CV_8UC3)]) }
    assert_raises(ArgumentError) { stitcher.stitch(stitched, [Mat.new(5, 5)]) }
  end

  # The OpenCV of bin/build-opencv has no windows.
  def test_windows_raise_without_a_gui
    skip "this OpenCV has a GUI" unless RbCV.current_ui_framework.empty?

    assert_raises(RbCV::Error) { color.imshow("window") }
  rescue RbCV::Error
    pass
  end
end
