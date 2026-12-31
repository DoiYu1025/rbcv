# frozen_string_literal: true

require_relative "test_helper"
require_relative "fuzz_usual"

class TestObjdetect < Minitest::Test
  include RbCV
  include FuzzUsual

  def on_paper(image) = image.copy_make_border(40, 40, 50, 50, BORDER_CONSTANT, 255)

  def test_qr_code
    code = QRCodeEncoder.new.encode("hello 日本")
    page = on_paper(code.resize([code.cols * 6, code.rows * 6], interpolation: INTER_NEAREST))
    text, corners, straight = QRCodeDetector.new.detect_and_decode(page)

    assert_equal "hello 日本", text
    assert_equal Encoding::UTF_8, text.encoding
    assert_equal 8, corners.to_a.flatten.size
    assert_equal straight.rows, straight.cols
    assert_nil QRCodeDetector.new.detect(Mat.new(100, 100))
    assert_equal "", QRCodeDetector.new.detect_and_decode(Mat.new(100, 100)).first
  end

  def test_qr_version_out_of_range
    assert_raises(ArgumentError) { QRCodeEncoder.new(QRCodeEncoder::Params.new(version: (2**31) - 1)) }
  end

  def test_aruco_marker
    page = on_paper(dictionary.generate_image_marker(7, 80))
    corners, ids, = Aruco::ArucoDetector.new(dictionary).detect_markers(page)

    assert_equal [7], ids.to_a.flatten
    assert_equal [50.0, 40.0], corners.first.to_a.flatten(1).first
    assert_same page, page.draw_detected_markers(corners, ids)
  end

  def test_charuco_board
    detector = Aruco::CharucoDetector.new(board)
    corners, ids, markers, = detector.detect_board(charts)
    objects, images = board.match_image_points(corners, ids)

    assert_equal 12, ids.to_a.flatten.size
    assert_equal 10, markers.size
    assert_equal [12, 12], [objects.to_a.flatten.size / 3, images.to_a.flatten.size / 2]
  end

  def test_a_board_from_a_detector_is_the_board_of_the_detector
    detector = Aruco::CharucoDetector.new(board)
    detector.board.legacy_pattern = true

    assert_predicate detector.board, :legacy_pattern?
  end

  def test_broken_dictionaries
    broken = Aruco::Dictionary.new(Mat.new(5, 5), -1, 0)

    assert_raises(ArgumentError) { broken.get_marker_bits(0) }
    assert_raises(ArgumentError) { Aruco::ArucoDetector.new(broken) }
    assert_raises(ArgumentError) { dictionary.get_marker_bits(-1) }
  end

  def test_wrong_ids
    corners, = Aruco::ArucoDetector.new(dictionary).detect_markers(charts)

    assert_raises(ArgumentError) { charts.draw_detected_markers(corners, floats([[1]], CV_32SC1)) }
    assert_raises(ArgumentError) { charts.draw_detected_markers(corners, Mat.new(corners.size, 1)) }
    assert_raises(ArgumentError) { board.match_image_points(corners, Mat.new(3, 3)) }
  end

  def test_detector_parameters_in_a_file
    file = FileStorage.new(".yml", FileStorage::WRITE | FileStorage::MEMORY)
    Aruco::DetectorParameters.new(marker_border_bits: 2).write_detector_parameters(file)
    read = Aruco::DetectorParameters.new
    FileStorage.open(file.close_and_get_string, FileStorage::READ | FileStorage::MEMORY) do |f|
      read.read_detector_parameters(f.root)
    end

    assert_equal 2, read.marker_border_bits
  end

  def test_color_checker
    checker = MCC::CChecker.new
    checker.box = [[10, 10], [80, 10], [80, 80], [10, 80]]
    detector = MCC::CCheckerDetector.new

    assert_equal [[10.0, 10.0], [80.0, 10.0], [80.0, 80.0], [10.0, 80.0]], checker.box
    refute detector.process(Mat.new(100, 100, CV_8UC3))
    assert_nil detector.best_color_checker
  end
end
