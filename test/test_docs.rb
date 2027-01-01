# frozen_string_literal: true

require "test_helper"
require "tmpdir"

# Runs the examples of docs/from-opencv.md, one after the other.
class TestDocs < Minitest::Test
  GUIDE = File.expand_path("../docs/from-opencv.md", __dir__)

  def test_examples
    scope = binding
    scope.local_variable_set(:image, RbCV::Mat.new(300, 400, RbCV::CV_8UC3).circle([110, 110], 80, 255, thickness: -1))
    scope.local_variable_set(:gray, scope.local_variable_get(:image).extract_channel(0))
    text = File.read(GUIDE)
    examples = []
    text.scan(/^```ruby\n(.*?)^```/m) { |(code)| examples << [code, Regexp.last_match.pre_match.count("\n") + 2] }
    assert_operator examples.size, :>, 8
    Dir.mktmpdir do |directory|
      Dir.chdir(directory) do
        capture_io { examples.each { |code, line| scope.eval(code, GUIDE, line) } }
      end
    end
    assert_equal [300, 400], scope.local_variable_get(:marked).shape
  end

  def test_names
    text = File.read(GUIDE)
    text.scan(/RbCV::(?:\w+::)*[A-Z]\w*/).uniq.each do |name|
      next if name.match?(/\ARbCV::ML/) && !RbCV.const_defined?(:ML)

      assert Object.const_defined?(name), name
    end
  end
end
