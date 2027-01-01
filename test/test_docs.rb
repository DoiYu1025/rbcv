# frozen_string_literal: true

require "test_helper"
require "tmpdir"

# Runs the examples of the guides in docs, one after the other.
class TestDocs < Minitest::Test
  GUIDES = %w[from-opencv.md from-opencv.ja.md].map { |name| File.expand_path("../docs/#{name}", __dir__) }

  def test_examples
    GUIDES.each do |guide|
      scope = binding
      image = RbCV::Mat.new(300, 400, RbCV::CV_8UC3).circle([110, 110], 80, 255, thickness: -1)
      scope.local_variable_set(:image, image)
      scope.local_variable_set(:gray, image.extract_channel(0))
      assert_operator examples(guide).size, :>, 8
      Dir.mktmpdir do |directory|
        Dir.chdir(directory) do
          capture_io { examples(guide).each { |code, line| scope.eval(code, guide, line) } }
        end
      end
      assert_equal [300, 400], scope.local_variable_get(:marked).shape
    end
  end

  # Only comments and strings are translated.
  def test_same_examples
    english, japanese = GUIDES.map do |guide|
      examples(guide).map { |code, _| code.gsub(/"[^"]*"/, '""').gsub(/ *#.*/, "") }
    end

    assert_equal english, japanese
  end

  def test_names
    english, japanese = GUIDES.map { |guide| read(guide).scan(/RbCV::(?:\w+::)*[A-Z]\w*/).uniq.sort }
    assert_equal english, japanese
    english.each do |name|
      next if name.match?(/\ARbCV::ML/) && !RbCV.const_defined?(:ML)

      assert Object.const_defined?(name), name
    end
  end

  private

  def read(guide) = File.read(guide, encoding: "UTF-8")

  # [[code, line], ...]
  def examples(guide)
    found = []
    read(guide).scan(/^```ruby\n(.*?)^```/m) do |(code)|
      found << [code, Regexp.last_match.pre_match.count("\n") + 2]
    end
    found
  end
end
