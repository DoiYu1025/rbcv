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

  def test_bad_arguments_raise
    [[-1, 1], [1, -1], [1, 1, -1], [1, 1, 1 << 20], [1, 1, 13], [2**31 - 1, 2**31 - 1, RbCV::CV_64FC4]].each do |args|
      assert_raises(ArgumentError, args.inspect) { Mat.new(*args) }
    end
    assert_raises(ArgumentError) { Mat.from_binary("abc", 2, 2) }
    assert_raises(TypeError) { Mat.new(nil, 1) }
    assert_raises(TypeError) { Mat.from_binary(nil, 1, 1) }
    assert_raises(RangeError) { Mat.new(2**40, 1) }
    assert_raises(StandardError) { Mat.allocate.rows }
  end

  def test_opencv_errors_become_rbcv_error
    # 2**60 bytes passes our checks but cannot be allocated.
    assert_raises(RbCV::Error) { Mat.new(2**30, 2**25, RbCV::CV_64FC4) }
  end

  def test_gc_reclaims_pixels
    skip "needs /proc" unless File.exist?("/proc/self/status")
    300.times { Mat.new(2000, 2000, RbCV::CV_8UC3) } # 3.6 GB in total
    peak_mb = File.read("/proc/self/status")[/VmHWM:\s+(\d+)/, 1].to_i / 1024
    assert_operator peak_mb, :<, 1000
  end
end
