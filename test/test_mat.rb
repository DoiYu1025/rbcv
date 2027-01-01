# frozen_string_literal: true

require "test_helper"

class TestMat < Minitest::Test
  Mat = RbCV::Mat

  def test_new_is_zeroed
    m = Mat.new(2, 3, RbCV::CV_8UC3)
    assert_equal [2, 3, 3, RbCV::CV_8UC3], [m.rows, m.cols, m.channels, m.type]
    assert_equal "\0".b * 18, m.to_binary
    refute_predicate m, :empty?
    assert_predicate Mat.new(0, 0), :empty?
    assert_equal "", Mat.new(0, 0).to_binary
  end

  def test_binary_round_trip
    data = [1.5, -2.0, 3.25, 4.0].pack("e*")
    m = Mat.from_binary(data, 2, 2, RbCV::CV_32FC1)
    assert_equal data, m.to_binary
    assert_equal Encoding::BINARY, m.to_binary.encoding
    [m.clone, m.dup].each { |c| assert_equal data, c.to_binary }
  end

  def test_array_round_trip
    { RbCV::CV_8UC1 => [[1, 2], [3, 255]], RbCV::CV_32FC1 => [[1.5, -2.0]], RbCV::CV_16FC1 => [[0.5]],
      RbCV::CV_8UC3 => [[[1, 2, 3], [4, 5, 6]]], RbCV::CV_64SC1 => [[-(2**62) - 1]] }.each do |type, rows|
      m = Mat.from_array(rows, type)
      assert_equal [type, rows], [m.type, m.to_a]
      assert_equal rows, m.to_a
    end
    assert_equal [[255, 0]], Mat.from_array([[300, -1]], RbCV::CV_8UC1).to_a
    assert_predicate Mat.from_array([], RbCV::CV_8UC1), :empty?
    assert_equal [], Mat.new(0, 3).to_a
    assert_raises(ArgumentError) { Mat.from_array([[1], [1, 2]], RbCV::CV_8UC1) }
    assert_raises(ArgumentError) { Mat.from_array([[[1, 2]]], RbCV::CV_8UC3) }
    assert_raises(TypeError) { Mat.from_array([1, 2], RbCV::CV_8UC1) }
    assert_raises(ArgumentError) { Mat.from_array([[1]], 13) }
  end

  def test_more_than_two_dimensions
    m = Mat.from_array([[1, 2, 3, 4]], RbCV::CV_8UC1).reshape([2, 1, 2])
    assert_equal [2, 1, 2], m.shape
    assert_equal [[[1, 2]], [[3, 4]]], m.to_a
    assert_equal [1, 2, 3, 4], m.to_binary.bytes
    assert_raises(IndexError) { m[0, 0] }
    assert_raises(ArgumentError) { m.crop(0, 0, 1, 1) }
  end

  def test_equality_and_inspect
    m = Mat.from_array([[1, 2], [3, 4]], RbCV::CV_8UC1)
    assert_equal m, m.dup
    assert_equal m, Mat.from_array([[0, 1, 2], [0, 3, 4]], RbCV::CV_8UC1).crop(1, 0, 2, 2)
    [m.add(1), Mat.from_array(m.to_a, RbCV::CV_32FC1), m.reshape([1, 4]), Mat.new(0, 0), m.to_a, nil].each do |other|
      refute_equal m, other
    end
    assert_equal "#<RbCV::Mat 2x2 CV_8UC1>", m.inspect
    assert_equal "#<RbCV::Mat 60x80 CV_32FC3>", Mat.new(60, 80, RbCV::CV_32FC3).inspect
  end

  def test_convert_to
    m = Mat.from_array([[[0, 100, 255]]], RbCV::CV_8UC3)
    converted = m.convert_to(RbCV::CV_32FC1, 0.5, 1)
    assert_equal [RbCV::CV_32FC3, [[[1, 51, 128.5]]]], [converted.type, converted.to_a]
    assert_equal [[[0, 200, 255]]], m.convert_to(RbCV::CV_8UC1, alpha: 2).to_a
    assert_equal m, m.convert_to(rtype: RbCV::CV_8UC1)
    refute_same m, m.convert_to(RbCV::CV_8UC1)
  end

  def test_clone_keeps_frozen
    m = Mat.new(2, 2).freeze
    assert_equal [true, false, false, true],
                 [m.clone, m.clone(freeze: false), m.dup, m.dup.clone(freeze: true)].map(&:frozen?)
    assert_raises(FrozenError) { m.clone.rectangle([0, 0], [1, 1], 1) }
  end

  def test_keywords
    m = Mat.new(rows: 2, cols: 3, type: RbCV::CV_32FC1)
    assert_equal [2, 3, RbCV::CV_32FC1], [m.rows, m.cols, m.type]
    assert_equal [1, 3], Mat.new(4, 4).crop(x: 1, y: 2, width: 3, height: 1).shape
    assert_raises(ArgumentError) { Mat.new(2, 3, depth: 1) }
  end

  # Moving the classes and the constants used to break the methods.
  def test_compaction
    skip "GC.compact is not supported" unless GC.respond_to?(:verify_compaction_references)
    code = <<~RUBY
      m = RbCV::Mat.new(8, 8).add(3)
      GC.verify_compaction_references(toward: :empty, expand_heap: true)
      print [RbCV::Mat.new(2, 2).to_a, m.crop(0, 0, 1, 1)[0, 0], m.blur([3, 3]) == m, RbCV::Contour.new([[1, 2]]).to_a.map(&:to_a),
             RbCV::Contour.new([[0, 0], [2, 0], [2, 2]]).min_area_rect.class, m.min_max_loc.max_loc.to_a]
    RUBY
    output = IO.popen([RbConfig.ruby, "-I#{File.expand_path("../lib", __dir__)}", "-rrbcv", "-e", code], &:read)
    assert_equal "[[[0, 0], [0, 0]], [3], true, [[1, 2]], RbCV::RotatedRect, [0, 0]]", output
  end

  def test_bad_arguments_raise
    [[-1, 1], [1, -1], [1, 1, -1], [1, 1, 1 << 20], [1, 1, 13],
     [(2**31) - 1, (2**31) - 1, RbCV::CV_64FC4]].each do |args|
      assert_raises(ArgumentError, args.inspect) { Mat.new(*args) }
    end
    assert_raises(ArgumentError) { Mat.from_binary("abc", 2, 2) }
    assert_raises(TypeError) { Mat.new(nil, 1) }
    assert_raises(TypeError) { Mat.from_binary(nil, 1, 1) }
    assert_raises(RangeError) { Mat.new(2**40, 1) }
    assert_equal 0, Mat.allocate.rows
  end

  def test_opencv_errors_become_rbcv_error
    # 2**60 bytes passes our checks but cannot be allocated.
    assert_raises(RbCV::Error) { Mat.new(2**30, 2**25, RbCV::CV_64FC4) }
  end

  def test_new_with_color
    assert_equal [[[255, 0, 9]] * 3] * 2, Mat.new(2, 3, RbCV::CV_8UC3, [255, 0, 9]).to_a
    assert_equal [[7, 7]], Mat.new(1, 2, color: 7).to_a
    assert_equal [[[0.5, 0.5]]], Mat.new(1, 1, RbCV::CV_32FC2, 0.5).to_a
    assert_equal Mat.new(2, 2), Mat.new(2, 2, RbCV::CV_8UC1, nil)
    assert_predicate Mat.new(0, 3, RbCV::CV_8UC3, 1), :empty?
  end

  def test_fill
    image = Mat.new(3, 2, RbCV::CV_8UC3)

    assert_same image, image.fill([1, 2, 3])
    assert_equal [[[1, 2, 3]] * 2] * 3, image.to_a
    image.fill(5, mask: Mat.from_array([[0, 1], [0, 0], [255, 0]], RbCV::CV_8UC1))

    assert_equal [[[1, 2, 3], [5, 5, 5]], [[1, 2, 3]] * 2, [[5, 5, 5], [1, 2, 3]]], image.to_a
  end

  def test_fill_with_itself_as_the_mask
    mask = Mat.from_array([[0, 1, 2]], RbCV::CV_8UC1)

    assert_equal [[0, 9, 9]], mask.fill(9, mask).to_a
  end

  def test_fill_of_any_type
    five = Mat.merge([Mat.new(2, 3, RbCV::CV_16SC1)] * 5).fill([1, 2, 3, 4, -5])

    assert_equal [1, 2, 3, 4, -5], five[2, 1]
    assert_equal [2**62], Mat.new(1, 1, RbCV::CV_64SC1, 2**62)[0, 0]
    assert_equal [(2**32) - 1], Mat.new(1, 1, RbCV::CV_32UC1, 1e20)[0, 0]
    assert_equal [255, 0, 128], Mat.new(1, 1, RbCV::CV_8UC3, [1e20, -5, 127.6])[0, 0]
  end

  def test_set_pixel
    image = Mat.new(2, 3, RbCV::CV_8UC3)
    image[2, 1] = [1, 2, 3]
    image[0, 0] = 9

    assert_equal [[[9, 9, 9], [0, 0, 0], [0, 0, 0]], [[0, 0, 0], [0, 0, 0], [1, 2, 3]]], image.to_a
    assert_raises(IndexError) { image[3, 0] = 1 }
    assert_raises(IndexError) { image[-1, 0] = 1 }
  end

  def test_bad_colors
    image = Mat.new(2, 3, RbCV::CV_8UC3)

    assert_raises(ArgumentError) { image.fill([1, 2]) }
    assert_raises(ArgumentError) { image.fill(Float::NAN) }
    assert_raises(ArgumentError) { image.fill(1, Mat.new(1, 1)) }
    assert_raises(TypeError) { image.fill("red") }
    assert_raises(TypeError) { image.fill(nil) }
    assert_raises(FrozenError) { image.dup.freeze.fill(1) }
    assert_raises(FrozenError) { image.dup.freeze[0, 0] = 1 }
  end

  def test_size
    image = Mat.new(2, 3)

    assert_equal RbCV::Size.new(3, 2), image.size
    assert_equal [3, 2], [image.width, image.height]
    assert_equal [6, 4], Mat.new(1, 1).resize(RbCV::Size.new(6, 4)).size.to_a
  end

  def test_gc_reclaims_pixels
    skip "needs /proc" unless File.exist?("/proc/self/status")
    300.times { Mat.new(2000, 2000, RbCV::CV_8UC3) } # 3.6 GB in total
    peak_mb = File.read("/proc/self/status")[/VmHWM:\s+(\d+)/, 1].to_i / 1024
    assert_operator peak_mb, :<, 1000
  end

  class Photo < RbCV::Mat
    attr_reader :title

    def initialize(title, *)
      super(*)
      @title = title
    end
  end
  private_constant :Photo

  def test_subclass
    photo = Photo.new("cat", 2, 3, :cv_8uc1, 7)
    copy = photo.dup
    copy[0, 0] = 1
    assert_equal [Photo, "cat", [[7, 7, 7], [7, 7, 7]]], [photo.class, photo.title, photo.to_a]
    assert_equal [Photo, "cat", [[1, 7, 7], [7, 7, 7]]], [copy.class, copy.title, copy.to_a]
    assert_instance_of RbCV::Mat, photo.blur([1, 1])
    outline = Class.new(RbCV::Contour)
    assert_instance_of outline, outline.new([[1, 2]]).dup
  end

  def test_initialize_only_once
    mat = RbCV::Mat.new(2, 2, :cv_8uc1)
    assert_raises(TypeError) { mat.send(:initialize, 3, 3) }
    assert_raises(TypeError) { mat.send(:initialize_copy, RbCV::Mat.new(3, 3)) }
    assert_raises(TypeError) { RbCV::Contour.new([[1, 2]]).send(:initialize, [[3, 4]]) }
    assert_raises(TypeError) { RbCV::Mat.allocate.send(:initialize_copy, 1) }
    assert_raises(TypeError) { RbCV::Contour.allocate.send(:initialize_copy, 1) }
    assert_empty RbCV::Mat.allocate
    assert_predicate mat.dup.freeze.clone, :frozen?
    refute_predicate mat.dup.freeze.dup, :frozen?
    refute_predicate mat.freeze.clone(freeze: false), :frozen?
  end
end
