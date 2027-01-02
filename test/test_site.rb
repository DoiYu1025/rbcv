# frozen_string_literal: true

require "test_helper"
require_relative "../site/images"

# Runs the code of the site, and compares the images with those that the pages show.
class TestSite < Minitest::Test
  LANGUAGES = [nil, "ja"].freeze
  # These need a model or a screen.
  NOT_RUN = /onnx|named_window/

  def test_images
    LANGUAGES.product(SiteImages::PAGES) do |language, page|
      in_directory do
        FileUtils.cp(%w[balls shapes page].map { |name| "#{SiteImages::IMAGES}/#{name}.png" }, ".")
        output = SiteImages.run(page, language)
        file = "#{SiteImages::OUTPUT}/#{File.basename(page)}.txt"
        assert_equal(File.exist?(file) ? File.read(file) : "", output)
        made = Dir["*.png"] - %w[balls.png shapes.png page.png]
        refute_empty made
        made.each { |name| assert_same_image "#{SiteImages::IMAGES}/#{name}", name }
      end
    end
  end

  def test_short_examples
    scope = binding
    short_example_images.each { |name, value| scope.local_variable_set(name, value) }
    blocks = read("examples/index").scan(/^```ruby\n(.*?)^```/m).flatten
    blocks = blocks.grep_v(NOT_RUN)
    blocks = blocks.grep_v(/RbCV::ML/) unless RbCV.const_defined?(:ML)

    assert_operator blocks.size, :>=, 7
    in_directory { capture_io { blocks.each { |code| scope.eval(code, "site/examples/index.md") } } }
  end

  # Only comments and prose are translated.
  def test_same_code
    pages = Dir["#{SiteImages::ROOT}/{guide,examples}/*.md"].map { |file| file[%r{(guide|examples)/\w[^.]*}] }
    pages.each do |page|
      english, japanese = LANGUAGES.map { |language| read(page, language).scan(/^ *```.*?^ *```/m) }

      assert_equal(*[english, japanese].map { |blocks| blocks.map { |code| code.gsub(%r{ *(?:# |// ).*}, "") } }, page)
    end
  end

  private

  def read(page, language = nil)
    File.read([SiteImages::ROOT, language, "#{page}.md"].compact.join("/"), encoding: "UTF-8")
  end

  def in_directory(&)
    Dir.mktmpdir { |directory| Dir.chdir(directory, &) }
  end

  # Not equal on every machine: the instructions of the processor round in different ways.
  def assert_same_image(expected, actual)
    expected = RbCV::Mat.imread(expected)
    actual = RbCV::Mat.imread(actual)

    assert_equal expected.size, actual.size
    assert_operator expected.absdiff(actual).mean.max, :<, 0.5
  end

  def short_example_images
    image = RbCV::Mat.imread("#{SiteImages::IMAGES}/balls.png")
    page = RbCV::Mat.imread("#{SiteImages::IMAGES}/page.png").resize([960, 960])
    { image: image, gray: image.cvt_color(:bgr2gray), image1: image, image2: image, frames: [image, image.flip(:both)],
      left: page.crop([0, 0, 620, 960]), right: page.crop([340, 0, 620, 960]) }
  end
end
