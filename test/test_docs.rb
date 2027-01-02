# frozen_string_literal: true

require "test_helper"
require "tmpdir"

# Runs the examples of the guide for people who know OpenCV. Each page works on its own.
class TestDocs < Minitest::Test
  PAGES = %w[from-opencv ja/from-opencv].map { |path| Dir[File.expand_path("../site/#{path}/*.md", __dir__)].sort }

  def test_examples
    assert_equal(*PAGES.map { |pages| pages.map { |page| File.basename(page) } })
    PAGES.each do |pages|
      assert_operator pages.sum { |page| examples(page).size }, :>=, 20
      pages.each { |page| run_page(page) }
    end
  end

  def test_names
    english, japanese = PAGES.map { |pages| pages.map { |page| read(page).scan(/RbCV::(?:\w+::)*[A-Z]\w*/).uniq.sort } }

    assert_equal english, japanese
    english.flatten.uniq.each do |name|
      next if name.start_with?("RbCV::ML") && !RbCV.const_defined?(:ML)

      assert Object.const_defined?(name), name
    end
  end

  # Links such as ./arguments#symbols-for-constants
  def test_anchors
    PAGES.flatten.each do |page|
      read(page).scan(%r{\]\(\./([\w-]+)#([^)]+)\)}) do |name, anchor|
        headings = read("#{File.dirname(page)}/#{name}.md").scan(/^##+ (.*)/).flatten
        ids = headings.map { |heading| heading.downcase.gsub(/[^\p{Word}]+/, "-") }

        assert_includes ids, anchor, page
      end
    end
  end

  private

  def run_page(page)
    scope = binding
    image = RbCV::Mat.new(300, 400, RbCV::CV_8UC3).circle([110, 110], 80, 255, thickness: -1)
    scope.local_variable_set(:image, image)
    scope.local_variable_set(:gray, image.extract_channel(0))
    Dir.mktmpdir do |directory|
      Dir.chdir(directory) do
        capture_io { examples(page).each { |code, line| scope.eval(code, page, line) } }
      end
    end
  end

  def read(page) = File.read(page, encoding: "UTF-8")

  # [[code, line], ...]
  def examples(page)
    found = []
    read(page).scan(/^```ruby[^\n]*\n(.*?)^```/m) do |(code)|
      found << [code, Regexp.last_match.pre_match.count("\n") + 2]
    end
    found
  end
end
