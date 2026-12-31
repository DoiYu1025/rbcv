# frozen_string_literal: true

require "test_helper"
require "tempfile"

class TestFlann < Minitest::Test
  include RbCV

  def data = @data ||= Mat.new(200, 8, CV_32FC1).randu(0, 100)
  def row(index) = data.crop(0, index, 8, 1)

  def test_every_index_finds_the_point_itself
    settings = [{ algorithm: FLANN::FLANN_INDEX_LINEAR }, { algorithm: FLANN::FLANN_INDEX_KDTREE, trees: 4 },
                { algorithm: FLANN::FLANN_INDEX_KMEANS, branching: 8, iterations: 5 },
                { algorithm: FLANN::FLANN_INDEX_COMPOSITE }, { algorithm: FLANN::FLANN_INDEX_KDTREE_SINGLE },
                { "algorithm" => FLANN::FLANN_INDEX_HIERARCHICAL, "leaf_size" => 10 }]
    settings.each do |params|
      found = FLANN::Index.new(data, params).knn_search(row(5), 3, { checks: 200 })

      assert_equal 5, found.indices[0, 0].first
      assert_equal 0, found.dists[0, 0].first
      assert_equal [1, 3], found.indices.shape.first(2)
    end
  end

  def test_exact_neighbours
    points = Mat.from_array([[0, 0], [1, 0], [5, 0], [9, 0]], CV_32FC1)
    index = FLANN::Index.new(points, { algorithm: FLANN::FLANN_INDEX_LINEAR })

    found = index.knn_search(Mat.from_array([[2, 0], [8, 0]], CV_32FC1), 2)

    assert_equal [[1, 0], [3, 2]], found.indices.to_a
    assert_equal [[1, 4], [1, 9]], found.dists.to_a # squares

    found = index.radius_search(Mat.from_array([[2, 0]], CV_32FC1), 4.5, 10)

    assert_equal [2, [[1, 0]]], [found.count, found.indices.to_a]
  end

  def test_binary_features
    codes = Mat.new(100, 32).randu(0, 256)
    index = FLANN::Index.new(codes, { algorithm: FLANN::FLANN_INDEX_LSH, table_number: 6, key_size: 12 })

    assert_equal FLANN::FLANN_DIST_HAMMING, index.distance
    assert_equal [[7]], index.knn_search(codes.crop(0, 7, 32, 1), 1).indices.to_a
    assert_raises(ArgumentError) { index.build(Mat.new(20, 7), { algorithm: FLANN::FLANN_INDEX_LSH }) }
  end

  def test_save_and_load
    Tempfile.create do |file|
      FLANN::Index.new(data, { algorithm: FLANN::FLANN_INDEX_KDTREE }).save(file.path)
      index = FLANN::Index.new.load(data, file.path)

      assert_equal FLANN::FLANN_INDEX_KDTREE, index.algorithm
      assert_equal 5, index.knn_search(row(5), 1).indices[0, 0].first
      assert_raises(RbCV::Error) { index.load(row(1), file.path) }
      assert_raises(RbCV::Error) { index.knn_search(row(5), 1) }
    end
  end

  def test_not_built
    index = FLANN::Index.new

    assert_raises(RbCV::Error) { index.knn_search(row(0), 1) }
    assert_raises(RbCV::Error) { index.radius_search(row(0), 1.0, 1) }
    assert_raises(RbCV::Error) { index.save("/tmp/never") }
  end

  def test_wrong_settings
    error = assert_raises(ArgumentError) { FLANN::Index.new(data, { algorithm: 1, tree: 4 }) }

    assert_match(/no setting named tree/, error.message)
    assert_raises(ArgumentError) { FLANN::Index.new(data, { algorithm: 1, trees: 0 }) }
    assert_raises(TypeError) { FLANN::Index.new(data, { algorithm: 1, trees: "4" }) }
    assert_raises(TypeError) { FLANN::Index.new(data, 1) }
    assert_raises(ArgumentError) { FLANN::Index.new(data, { algorithm: 0 }).radius_search(data, 1.0, 1) }
  end

  def test_infinite_distances
    # OpenCV split the points forever.
    broken = Mat.from_array(Array.new(50) { [Float::NAN] * 8 }, CV_32FC1)
    assert_raises(ArgumentError) { FLANN::Index.new(broken, { algorithm: FLANN::FLANN_INDEX_KMEANS, branching: 4 }) }
  end

  def test_matcher
    codes = Mat.new(100, 32).randu(0, 256)
    matcher = FlannBasedMatcher.new({ algorithm: FLANN::FLANN_INDEX_LSH, table_number: 6, key_size: 12 },
                                    { checks: 50 })

    assert_equal (0...100).to_a, matcher.match(codes, codes).map(&:train_idx)
    assert_raises(ArgumentError) { matcher.add([Mat.new(5, 4)]) }
  end

  def test_masks_for_radius_match
    matcher = BFMatcher.new
    matcher.add([data, data])

    assert_raises(ArgumentError) { matcher.radius_match(data, 1, [Mat.new(200, 200)]) }
  end
end
