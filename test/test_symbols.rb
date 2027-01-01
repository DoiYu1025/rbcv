# frozen_string_literal: true

require "test_helper"

class TestSymbols < Minitest::Test
  include RbCV

  def setup
    @image = Mat.new(40, 60, :cv_8uc3, color: [20, 40, 200])
    @image.rectangle([10, 10], [30, 30], [250, 200, 10], :filled)
    @gray = @image.cvt_color(:bgr2gray)
  end

  def test_same_as_constants
    assert_equal @image.cvt_color(COLOR_BGR2GRAY), @gray
    assert_equal @image.flip(1), @image.flip(:horizontal)
    assert_equal @image.rotate(ROTATE_90_CLOCKWISE), @image.rotate(:rotate_90_clockwise)
    assert_equal @image.resize([20, 20], 0, 0, INTER_AREA), @image.resize([20, 20], interpolation: :area)
    assert_equal @gray.sobel(CV_16SC1, 1, 0), @gray.sobel(:cv_16sc1, 1, 0)
    assert_equal @image.dup.put_text("a", [1, 20], FONT_HERSHEY_SIMPLEX, 1, [0, 0, 0], 1, LINE_AA),
                 @image.dup.put_text("a", [1, 20], :hershey_simplex, 1, [0, 0, 0], 1, :line_aa)
    assert_equal CV_32FC3, @image.convert_to(:cv_32fc3).type
    assert_equal 1, @gray.threshold(100, 255, :binary).image.find_contours(:external, :approx_simple).contours.size
  end

  def test_combined
    both = @gray.threshold(0, 255, THRESH_BINARY | THRESH_OTSU)
    assert_equal both, @gray.threshold(0, 255, %i[binary otsu])
    assert_equal both, @gray.threshold(0, 255, [THRESH_BINARY, :otsu])
    points = Mat.from_array([[1, 1], [2, 2], [9, 9]], type: :cv_32fc1)
    result = points.kmeans(2, criteria: [%i[count eps], 10, 0.1], attempts: 3, flags: :pp_centers)
    assert_equal result.labels.to_a[0], result.labels.to_a[1]
    # Only flags can be combined.
    assert_raises(TypeError) { @image.cvt_color([:bgr2gray]) }
  end

  def test_settings_of_files
    small, large = [10, 95].map { |quality| @image.imencode(".jpg", params: { jpeg_quality: quality }).size }
    assert_operator small, :<, large
    assert_equal @image.imencode(".jpg", [IMWRITE_JPEG_QUALITY, 10]), @image.imencode(".jpg", { jpeg_quality: 10 })
    assert_equal @image.imencode(".jpg", [IMWRITE_JPEG_QUALITY, 10]), @image.imencode(".jpg", [:jpeg_quality, 10])
    assert_equal @image.imencode(".png", [IMWRITE_PNG_STRATEGY, IMWRITE_PNG_STRATEGY_FILTERED]),
                 @image.imencode(".png", params: { png_strategy: :filtered })
    assert_kind_of String, @image.imencode(".jpg", params: { jpeg_progressive: true })
    assert_raises(ArgumentError) { @image.imencode(".jpg", params: { "jpeg_quality" => 10 }) }
  end

  def test_attributes_and_classes
    matcher = DescriptorMatcher.new(:bruteforce_hamming)
    assert_equal matcher.class, DescriptorMatcher.new("BruteForce").class
    assert_equal DISOpticalFlow.new(DISOpticalFlow::PRESET_FAST).finest_scale, DISOpticalFlow.new(:fast).finest_scale
    index = { algorithm: :kdtree, trees: 2 }
    data = Mat.from_array([[1, 1], [5, 5]], type: :cv_32fc1)
    query = Mat.from_array([[4, 4]], type: :cv_32fc1)
    assert_equal [[1]], FLANN::Index.new(data, index).knn_search(query, 1).indices.to_a
  end

  def test_unknown
    error = assert_raises(ArgumentError) { @image.cvt_color(:bgr2grey) }
    assert_match(/:bgr2grey; did you mean :bgr2gray/, error.message)
    error = assert_raises(ArgumentError) { @gray.find_contours(:outer, :approx_none) }
    assert_match(/use :external, :list/, error.message)
    error = assert_raises(ArgumentError) { @image.imencode(".jpg", params: { jpg_quality: 1 }) }
    assert_match(/:jpeg_quality/, error.message)
  end

  # Nothing else would notice a symbol that OpenCV renamed.
  def test_documented_symbols
    text = File.read(File.expand_path("../docs/symbols.md", __dir__))
    { "ColorConversionCodes" => %w[bgr2gray bgr2hsv], "InterpolationFlags" => %w[nearest linear inverse_map],
      "ThresholdTypes" => %w[binary otsu], "LineTypes" => %w[filled line_aa],
      "mat types" => %w[cv_8uc1 cv_32fc2] }.each do |list, symbols|
      section = text[/^## #{list}\n.*?(?=^## )/m]
      symbols.each { |symbol| assert_includes section, "`:#{symbol}`" }
    end
  end
end
