# frozen_string_literal: true

require "test_helper"

class TestVideo < Minitest::Test
  include RbCV

  # 10 frames of 64x48 at 5 fps. Frame i is filled with gray level 20 * i.
  MP4 = File.expand_path("fixtures/gray.mp4", __dir__)
  AVI = File.expand_path("fixtures/gray.avi", __dir__)

  def levels(frames) = frames.map { |frame| (frame[32, 24].first / 20.0).round }

  def test_reads_every_frame
    [MP4, AVI].each do |path|
      VideoCapture.open(path) do |video|
        assert_equal [64, 48, 5.0, 10], [video.width, video.height, video.fps, video.frame_count]
        frames = video.to_a
        assert_equal (0..9).to_a, levels(frames)
        assert_equal [48, 64, CV_8UC3], [frames[0].rows, frames[0].cols, frames[0].type]
        assert_nil video.read
      end
    end
  end

  def test_enumerable_and_seek
    video = VideoCapture.new(MP4)
    assert_equal [0, 1], levels(video.first(2))
    assert video.set(CAP_PROP_POS_FRAMES, 7)
    assert_equal [7, 8, 9], levels(video.each)
  end

  def test_close
    escaped = VideoCapture.open(MP4) { |video| video }
    refute_predicate escaped, :open?
    assert_raises(Error) { escaped.read }
    assert_raises(Error) { escaped.fps }
    assert_nil escaped.close
    assert_raises(RuntimeError) { VideoCapture.open(MP4) { |video| (escaped = video) && raise("stop") } }
    refute_predicate escaped, :open?
  end

  def test_bad_sources
    assert_raises(Error) { VideoCapture.new("missing.mp4") }
    assert_raises(Error) { VideoCapture.new(__FILE__) }
    assert_raises(Error) { VideoCapture.new(99) }
    assert_raises(TypeError) { VideoCapture.new(nil) }
    assert_raises(ArgumentError) { VideoCapture.new("#{MP4}\0") }
  end

  def test_threads_cannot_corrupt_a_shared_video
    video = VideoCapture.new(MP4)
    results = Array.new(4) do
      Thread.new do
        Array.new(200) do
          video.set(CAP_PROP_POS_FRAMES, 0)
          video.read
        rescue Error => e
          e
        end
      end
    end.flat_map(&:value)
    errors = results.grep(Error)
    assert_empty errors.map(&:message).uniq - ["video is in use by another thread"]
    refute_empty results.grep(Mat)
  end
end
