# frozen_string_literal: true

require "test_helper"
require "tmpdir"

class TestClasses < Minitest::Test
  include RbCV

  # Rectangles of different sizes and gray levels: corners and blobs at known places.
  def scene
    image = Mat.new(200, 300)
    [[40, 40, 90], [150, 60, 160], [80, 130, 220], [220, 120, 255]].each do |x, y, level|
      image.rectangle([x, y], [x + 30, y + 20], level, FILLED)
    end
    image
  end

  # Random blocks: every place looks different.
  def texture = Mat.new(20, 30).tap { |m| m.randu(0, 255) }.resize([300, 200], interpolation: INTER_CUBIC)

  def test_attributes
    clahe = CLAHE.new(2, [4, 4])
    assert_equal [2.0, Size.new(4, 4)], [clahe.clip_limit, clahe.tiles_grid_size]
    clahe.clip_limit = 5.5
    clahe.tiles_grid_size = [2, 3]
    assert_equal [5.5, Size.new(2, 3)], [clahe.clip_limit, clahe.tiles_grid_size]
    assert_equal [40.0, Size.new(8, 8)], [CLAHE.new.clip_limit, CLAHE.new.tiles_grid_size]
    assert_equal 3.0, CLAHE.new(clip_limit: 3).clip_limit
    fast = FastFeatureDetector.new(20, false)
    refute_predicate fast, :nonmax_suppression?
    assert_equal FastFeatureDetector::TYPE_9_16, fast.type
    assert_raises(FrozenError) { clahe.freeze.clip_limit = 1 }
  end

  def test_clahe
    gradient = Mat.from_array(Array.new(64) { |y| Array.new(64) { |x| 100 + ((x + y) / 8) } }, CV_8UC1)
    range = CLAHE.new(4, [2, 2]).apply(gradient).min_max_loc
    assert_operator range.max_val - range.min_val, :>, 40
    assert_raises(Error) { CLAHE.new.apply(Mat.new(5, 5, CV_8UC3)) }
  end

  def test_objects
    assert_equal [CLAHE, Algorithm], CLAHE.ancestors.first(2)
    subclass = Class.new(ORB) do
      def initialize(count) = super(nfeatures: count)
    end
    assert_equal 7, subclass.new(7).max_features
    assert_equal "Feature2D.ORB", subclass.new(7).default_name
    assert_raises(TypeError, NoMethodError) { Feature2D.new }
    assert_raises(TypeError) { ORB.allocate.max_features }
    assert_raises(TypeError) { ORB.new.dup }
    assert_raises(TypeError) { ORB.new.send(:initialize) }
    assert_raises(ArgumentError) { ORB.new(bad: 1) }
    assert_raises(TypeError) { AffineFeature.new(CLAHE.new) }
    assert_raises(TypeError) { AffineFeature.new(5) }
  end

  def test_huge_sigma
    # OpenCV used all memory.
    assert_raises(ArgumentError) { SIFT.new(sigma: Float::INFINITY) }
    assert_raises(ArgumentError) { SIFT.new(n_octave_layers: 0) }
  end

  def test_threads_cannot_share_an_object
    sift = SIFT.new
    affine = AffineFeature.new(sift)
    noise = Mat.new(300, 300).tap { |m| m.randu(0, 255) }
    results = Array.new(4) do |i|
      Thread.new do
        Array.new(5) do
          (i.even? ? sift : affine).detect(noise).size
        rescue Error => e
          e.message
        end
      end
    end.flat_map(&:value)
    assert_empty results.grep(String).uniq - ["the object is in use by another thread"]
    refute_empty results.grep(Integer)
  end

  def test_detectors
    image = texture
    [SIFT.new, ORB.new, FastFeatureDetector.new, GFTTDetector.new, AffineFeature.new(ORB.new)].each do |detector|
      points = detector.detect(image)
      refute_empty points, detector.class
      assert_kind_of KeyPoint, points.first
      mask = Mat.new(200, 300).rectangle([0, 0], [100, 100], 255, FILLED)
      next if detector.is_a?(AffineFeature)

      assert(detector.detect(image, mask).all? { |p| p.pt.x < 101 && p.pt.y < 101 })
    end
    lists = ORB.new.detect([image, Mat.new(200, 300)])
    assert_equal [false, true], lists.map(&:empty?)

    regions = MSER.new.detect_regions(scene)
    assert_includes regions.map(&:rect), Rect.new(40, 40, 31, 21)
    assert_kind_of Contour, regions.first.points
  end

  def test_blobs
    image = Mat.new(100, 200).add(255)
    image.circle([50, 50], 10, 0, FILLED).circle([150, 40], 20, 0, FILLED)
    parameters = SimpleBlobDetector::Params.new(min_area: 600, max_area: 9999)
    assert_equal [600.0, true], [parameters.min_area, parameters.filter_by_area?]
    copy = parameters.dup
    copy.min_area = 100
    assert_equal [600.0, 100.0], [parameters.min_area, copy.min_area]
    blob, = blobs = SimpleBlobDetector.new(parameters).detect(image)
    assert_equal 1, blobs.size
    assert_in_delta 150, blob.pt.x, 0.5
    assert_in_delta 40, blob.pt.y, 0.5
    detector = SimpleBlobDetector.new
    detector.params = copy
    assert_equal 2, detector.detect(image).size
    assert_equal 100.0, detector.params.min_area
  end

  def test_matching
    image = texture
    moved = image.warp_affine(Mat.from_array([[1, 0, 12], [0, 1, 7]], CV_64FC1), [300, 200])
    { SIFT.new => NORM_L2, ORB.new => NORM_HAMMING }.each do |detector, norm|
      detector.detect_and_compute(image, nil) => { keypoints: from, descriptors: first }
      detector.detect_and_compute(moved, nil) => { keypoints: to, descriptors: second }
      assert_equal [from.size, detector.descriptor_size], first.shape
      matcher = BFMatcher.new(norm, true)
      matches = matcher.match(first, second)
      matches.min_by(10, &:distance).each do |match|
        start = from[match.query_idx].pt
        ending = to[match.train_idx].pt
        assert_in_delta 12, ending.x - start.x, 1.5
        assert_in_delta 7, ending.y - start.y, 1.5
      end
      drawn = Mat.draw_matches(image, from, moved, to, matches, match_color: [0, 0, 255])
      assert_equal [200, 600, 3], [*drawn.shape, drawn.channels]
    end
    points = [KeyPoint.new([5, 5], 4)]
    pairs = [[DMatch.new(0, 0, 0, 1.0)]]
    assert_equal [200, 600], Mat.draw_matches_knn(image, points, moved, points, pairs, matches_mask: [["\1"]]).shape
    drawn = image.draw_keypoints(ORB.new.detect(image), color: [0, 255, 0])
    assert_operator drawn.extract_channel(1).norm(NORM_INF, nil), :>=, 255
    canvas = Mat.new(200, 300, CV_8UC3)
    flags = DRAW_MATCHES_FLAGS_DRAW_OVER_OUTIMG
    assert_same canvas, image.draw_keypoints(points, canvas, flags: flags)
  end

  def test_matcher_with_training
    train = Mat.from_array([[0, 0], [10, 0], [0, 10], [10, 10]], CV_32FC1)
    query = Mat.from_array([[9, 2], [2, 9]], CV_32FC1)
    [BFMatcher.new, FlannBasedMatcher.new, DescriptorMatcher.new("BruteForce"),
     DescriptorMatcher.new(DescriptorMatcher::FLANNBASED)].each do |matcher|
      assert_predicate matcher, :empty?
      matcher.add([train]).train
      assert_equal [1, 2], matcher.match(query).map(&:train_idx)
      indexes = matcher.knn_match(query, 2).map { |pair| pair.map(&:train_idx) }
      assert_equal [[1, 3], [2, 3]], indexes
      assert_equal [train.to_a], matcher.train_descriptors.map(&:to_a)
      assert_predicate matcher.clear, :empty?
    end
    assert_instance_of BFMatcher, BFMatcher.new.copy(true)
  end

  def test_values
    point = KeyPoint.new([1, 2], 3)
    assert_equal [-1, 0, 0, -1], [point.angle, point.response, point.octave, point.class_id]
    assert_in_delta 1.0, point.overlap(point), 1e-6
    assert_equal [Point.new(1.0, 2.0)], KeyPoint.convert([point])
    assert_equal [Point.new(4.0, 5.0)], KeyPoint.convert([[4, 5]], 2.0).map(&:pt)
    rect = RotatedRect.new([10, 10], [4, 4], 0)
    assert_equal [Rect.new(8, 8, 5, 5), 4], [rect.bounding_rect, rect.points.size]
  end

  def test_ann_index
    items = Mat.from_array(Array.new(50) { |i| [i, i * 2, 0] }, CV_32FC1)
    index = ANNIndex.new(3)
    assert_raises(Error) { index.knn_search(items, 1) }
    index.add_items(items).build(10)
    found = index.knn_search(Mat.from_array([[7, 14, 0], [30, 60, 0]], CV_32FC1), 1)
    assert_equal [[7], [30]], found.indices.to_a
    assert_equal [[0.0], [0.0]], found.dists.to_a
    assert_raises(ArgumentError) { index.knn_search(Mat.new(1, 2, CV_32FC1), 1) }
    assert_raises(Error) { index.add_items(items) }
    Dir.mktmpdir do |dir|
      index.save("#{dir}/index")
      loaded = ANNIndex.new(3).load("#{dir}/index")
      assert_equal 50, loaded.item_number
      assert_equal [[7]], loaded.knn_search(Mat.from_array([[7, 14, 0]], CV_32FC1), 1).indices.to_a
      assert_raises(Error) { loaded.load("#{dir}/index") }
      disk = ANNIndex.new(3)
      disk.on_disk_build = "#{dir}/disk"
      assert_equal 50, disk.add_items(items).build(5).item_number
      assert_raises(Error) { ANNIndex.new(3).on_disk_build = "#{dir}/missing/disk" }
    end
  end

  def test_subdivision
    plane = Subdiv2D.new([0, 0, 100, 100])
    plane.insert([[10, 10], [90, 10], [50, 80]])
    assert_equal 7, plane.insert([50, 30])
    triangles = plane.triangle_list.select { |t| t.flat_map(&:to_a).all? { |v| v.between?(0, 100) } }
    assert_equal 3, triangles.size
    nearest = plane.find_nearest([52, 33])
    assert_equal [7, Point.new(50.0, 30.0)], [nearest.vertex, nearest.point]
    assert_equal Subdiv2D::PTLOC_VERTEX, plane.locate([50, 30]).location
    facets = plane.voronoi_facet_list([nearest.vertex])
    assert_equal [Point.new(50.0, 30.0)], facets.map(&:center)
    assert_instance_of Point, facets.first.vertices.first
    [-1, 10_000].each do |bad|
      assert_raises(ArgumentError) { plane.vertex(bad) }
      assert_raises(ArgumentError) { plane.edge_org(bad) }
      assert_raises(ArgumentError) { plane.voronoi_facet_list([bad]) }
    end
    assert_raises(ArgumentError) { plane.voronoi_facet_list([1]) }
  end

  def test_shape_detectors
    detector = LineSegmentDetector.new
    found = detector.detect(scene)
    assert_operator found.size, :>=, 12
    assert_instance_of LineSegment, found.first.line
    assert_nil found.first.nfa
    refute_nil LineSegmentDetector.new(LSD_REFINE_ADV).detect(scene).first.nfa
    assert_empty detector.detect(Mat.new(50, 50))

    canvas = Mat.new(200, 300, CV_8UC3)
    assert_same canvas, detector.draw_segments(canvas, found)
    assert_equal canvas, detector.draw_segments(Mat.new(200, 300, CV_8UC3), found.map(&:line))
    assert_equal Mat.new(200, 300, CV_8UC3), detector.draw_segments(Mat.new(200, 300, CV_8UC3), [])
    same = detector.compare_segments([300, 200], found, found.map(&:line))
    assert_equal [0, [200, 300]], [same.mismatches, same.image.shape]
    assert_raises(TypeError) { detector.draw_segments(canvas, [[1, 2, 3, 4]]) }

    hough = GeneralizedHoughBallard.new
    hough.votes_threshold = 20
    hough.set_template(scene.crop(30, 30, 60, 50))
    found = hough.detect(scene)
    assert_equal [Point.new(60.0, 55.0), 1.0, 0.0], [found.first.position, found.first.scale, found.first.angle]
    assert_operator found.first.votes, :>, 20
    guil = GeneralizedHoughGuil.new
    guil.xi = 45
    assert_equal 45.0, guil.xi
  end

  def test_file_storage
    matrix = Mat.from_array([[1.5, 2.5]], CV_64FC1)
    Dir.mktmpdir do |dir|
      %w[yml xml json].each do |extension|
        path = "#{dir}/settings.#{extension}"
        FileStorage.open(path, FileStorage::WRITE) do |file|
          file.write("count", 3).write("rate", 0.5).write("whole", 2.0).write("flag", true)
          file.write("name", "aあ").write("names", %w[x y]).write("matrix", matrix)
          file.start_write_struct("nested", FileNode::MAP).write("deep", 2**40).end_write_struct
        end
        escaped = FileStorage.open(path, FileStorage::READ) do |file|
          assert_equal [3.0, 0.5, "aあ"], [file["count"].real, file["rate"].real, file["name"].string]
          assert_equal [true, false], [file["count"].int?, file["whole"].int?]
          assert_equal %w[x y], Array.new(file["names"].size) { |i| file["names"][i].string }
          assert_equal matrix.to_a, file["matrix"].mat.to_a
          assert_equal [["deep"], (2**40).to_f], [file["nested"].keys, file["nested"]["deep"].real]
          assert_predicate file["missing"], :empty?
          assert_equal([3, 0.5, "aあ"], %w[count rate name].map { |name| file[name].value })
          assert_equal %w[x y], file["names"].map(&:value)
          values = %w[names nested missing].map { |name| file[name].value }
          assert_equal [%w[x y], { "deep" => 2**40 }, nil], values
          assert_equal matrix, file["matrix"].value
          assert_equal [2**40], file["nested"].children.map(&:value)
          [-> { file["name"].real }, -> { file["count"].string }, -> { file["count"].mat }]
            .each { |call| assert_raises(Error, &call) }
          file["nested"]
        end
        assert_raises(Error) { escaped.keys }
      end
      assert_raises(Error) { FileStorage.new("#{dir}/missing.yml", FileStorage::READ) }
    end
  end

  def test_file_storage_in_memory
    file = FileStorage.new(".json", FileStorage::WRITE | FileStorage::MEMORY)
    assert_raises(ArgumentError) { file.end_write_struct }
    orb = ORB.new(123)
    file.start_write_struct("orb", FileNode::MAP)
    orb.write(file)
    file.end_write_struct
    text = file.close_and_get_string
    refute_predicate file, :open?
    assert_raises(Error) { file.write("a", 1) }
    file = FileStorage.new(text, FileStorage::READ | FileStorage::MEMORY)
    assert_equal 123, ORB.new.read(file["orb"]).max_features
  end

  def test_tick_meter
    meter = TickMeter.new.start
    sleep 0.01
    assert_operator meter.stop.time_milli, :>=, 10
    assert_equal 1, meter.counter
  end

  def test_opencl_device
    assert_kind_of String, OCL::Device.default.name
    refute_predicate OCL::Device.new, :available?
  end

  # OpenCV crashes or never finishes with these.
  def test_dangerous_arguments_raise
    image = scene
    [
      -> { CLAHE.new.bit_shift = -1 },
      -> { CLAHE.new(1, [0, 8]) },
      -> { CLAHE.new.tiles_grid_size = [8, 0] },
      -> { LineSegmentDetector.new(LSD_REFINE_ADV, 5) },
      -> { AffineFeature.new(ORB.new, 5, 0, 1.4, 0) },
      -> { GeneralizedHoughGuil.new.tap { |h| h.xi = Float::INFINITY }.set_template(image) },
      -> { GeneralizedHoughBallard.new.tap { |h| h.min_dist = 1e300 }.set_template(image) },
      -> { ANNIndex.new(0) },
      -> { Mat.draw_matches_knn(image, [], image, [], [[DMatch.new(0, 0, 0, 1)]]) }
    ].each_with_index { |call, i| assert_raises(ArgumentError, "call #{i}", &call) }
  end
end
