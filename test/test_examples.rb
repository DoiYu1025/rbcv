# frozen_string_literal: true

require "test_helper"
require "open3"
require "rbconfig"
require "tmpdir"

# Runs the programs in examples/ with images that are drawn here.
class TestExamples < Minitest::Test
  ROOT = File.expand_path("..", __dir__)
  # These need a model and a screen.
  NOT_RUN = %w[faces window].freeze

  def setup
    @dir = Dir.mktmpdir
  end

  def teardown
    FileUtils.remove_entry(@dir)
  end

  def path(name)
    File.join(@dir, name)
  end

  def run_example(name, *args)
    Open3.capture2e(RbConfig.ruby, "-I#{ROOT}/lib", "#{ROOT}/examples/#{name}.rb", *args.map(&:to_s))
  end

  # Returns what the example prints.
  def example(name, *)
    output, status = run_example(name, *)
    assert_predicate status, :success?, output
    output
  end

  def save(name, image)
    image.imwrite(path(name))
    path(name)
  end

  def white(width, height)
    RbCV::Mat.new(height, width, :cv_8uc3, color: 255)
  end

  # An image with many different corners, always the same
  def scene(width, height)
    random = Random.new(1)
    image = white(width, height)
    300.times do
      corner = [random.rand(width), random.rand(height)]
      image.rectangle([*corner, 5 + random.rand(40), 5 + random.rand(40)], Array.new(3) { random.rand(256) }, :filled)
    end
    image.gaussian_blur([3, 3], 0)
  end

  # A square that goes to the right
  def video(name = "in.avi")
    codec = RbCV::VideoWriter.fourcc(*"MJPG".chars)
    RbCV::VideoWriter.open(path(name), codec, 10, [320, 240]) do |writer|
      30.times do |i|
        writer << white(320, 240).fill([90, 120, 90]).rectangle([20 + (i * 5), 100, 40, 40], [0, 0, 255], :filled)
      end
    end
    path(name)
  end

  def test_all_are_tested_and_listed
    names = Dir["#{ROOT}/examples/*.rb"].map { |file| File.basename(file, ".rb") }.sort
    source = File.read(__FILE__)
    list = File.read("#{ROOT}/examples/README.md")
    assert_equal names, list.scan(/^\| \[(\w+)\.rb\]\(\1\.rb\)/).flatten.sort
    assert_empty(names.reject { |name| NOT_RUN.include?(name) || source.include?("example(\"#{name}\"") })
  end

  def test_usage
    threads = Dir["#{ROOT}/examples/*.rb"].map do |file|
      name = File.basename(file, ".rb")
      Thread.new { [name, *run_example(name)] }
    end
    threads.map(&:value).each do |name, output, status|
      refute_predicate status, :success?, name
      assert_match(%r{\AUsage: ruby \S+examples/#{name}\.rb }, output)
    end
  end

  def test_shapes
    shapes = white(200, 150).circle([50, 60], 20, [0, 0, 200], :filled).rectangle([110, 40, 40, 50], 0, :filled)
    input = save("in.png", shapes)
    assert_match(/\A2 shapes/, example("contours", input, path("out.png")))
    assert_match(/\A1 red things/, example("find_color", input, path("out.png")))
    assert_match(/\A[1-9]\d* pixels/, example("edges", input, path("out.png")))
    assert_match(/\Aaverage color/, example("histogram", input, path("out.png")))
    assert_match(/\A\d+% is foreground/, example("grabcut", input, path("out.png"), 20, 30, 60, 60))
    assert_equal [200, 150], RbCV::Mat.imread(path("out.png")).size.to_a
  end

  def test_scan_document
    sheet = RbCV::Contour.new([[60, 40], [240, 60], [220, 260], [40, 230]])
    input = save("in.png", RbCV::Mat.new(300, 300, :cv_8uc3).fill_convex_poly(sheet, [255, 255, 255]))
    example("scan_document", input, path("out.png"))
    result = RbCV::Mat.imread(path("out.png"))
    # The outline is a few pixels outside of the sheet.
    assert_in_delta 186, result.width, 10
    assert_in_delta 205, result.height, 10
    assert_operator result.mean.min, :>, 220
  end

  def test_matching
    photo = scene(400, 300)
    object = save("object.png", photo.crop(100, 80, 150, 120))
    photo = save("photo.png", photo)
    assert_match(/\Aat 100, 80 with a score of 1.0 /, example("match_template", photo, object, path("out.png")))
    found, matches = example("match_images", object, photo, path("out.png")).scan(/\d+/).map(&:to_i)
    assert_operator found, :>, 10
    assert_operator found, :<=, matches
  end

  def test_panorama
    whole = scene(600, 300)
    left = save("left.png", whole.crop(0, 0, 380, 300))
    right = save("right.png", whole.crop(220, 0, 380, 300))
    assert_match(/\A\d+x\d+ -> /, example("panorama", path("out.png"), left, right))
    assert_in_delta 600, RbCV::Mat.imread(path("out.png")).width, 40
  end

  def test_codes
    example("qrcode", "--encode", "RbCV と Ruby", path("qr.png"))
    assert_equal "RbCV と Ruby\n", example("qrcode", path("qr.png")).force_encoding("UTF-8")
    example("aruco", "--marker", 7, path("marker.png"))
    assert_match(/\A7: .*^1 markers/m, example("aruco", path("marker.png"), path("out.png")))
  end

  def test_video
    input = video
    assert_match(/\A320x240, 10.0 frames/, example("video", input, path("out.avi")))
    assert_equal(30, RbCV::VideoCapture.open(path("out.avi"), &:count))
    assert_match(/\Aat most [1-9]/, example("motion", input, path("motion.avi")))
    assert_match(/\A[4-9]\d* points followed through 30 frames/, example("optical_flow", input, path("out.png")))
  end

  def test_calibrate
    board = RbCV::Mat.new(8 * 40, 11 * 40, :cv_8uc3, color: 255)
    70.times do |i|
      y, x = i.divmod(10)
      board.rectangle([20 + (x * 40), 20 + (y * 40), 40, 40], 0, :filled) if (x + y).even?
    end
    corners = [[0, 0], [440, 0], [440, 320], [0, 320]]
    views = [[[60, 60], [520, 90], [560, 400], [40, 420]], [[120, 40], [580, 80], [500, 440], [60, 380]],
             [[80, 100], [560, 40], [600, 440], [100, 360]]]
    photos = views.each_with_index.map do |view, i|
      matrix = RbCV::Contour.new(corners).get_perspective_transform(view)
      save("board#{i}.png", board.warp_perspective(matrix, [640, 480], border_value: [255, 255, 255]))
    end
    output = example("calibrate", path("out.png"), *photos)
    assert_equal 3, output.scan(": found").size
    assert_match(/^distortion: /, output)
  end

  def test_stereo_depth
    scene = scene(800, 400)
    left = save("left.png", scene.crop(0, 0, 760, 400))
    right = save("right.png", scene.crop(40, 0, 760, 400))
    assert_operator example("stereo_depth", left, right, path("out.png"))[/\A\d+/].to_i, :>, 50
  end

  def test_digits
    skip "needs the module ml" unless RbCV::CONTRIB_MODULES.include?(:ml)
    sheet = RbCV::Mat.new(1000, 200, :cv_8uc1)
    50.times do |y|
      10.times { |x| sheet.put_text((y / 5).to_s, [(x * 20) + 3 + (x % 3), (y * 20) + 16], :hershey_plain, 1, 255) }
    end
    correct, count = example("digits", save("digits.png", sheet)).scan(/\d+/).map(&:to_i)
    assert_equal 250, count
    assert_operator correct, :>, 225
  end
end
