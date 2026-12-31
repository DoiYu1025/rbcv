# frozen_string_literal: true

require "test_helper"
require "tmpdir"

# Files with numbers that make OpenCV write or read outside the memory. RbCV has to reject them before that.
class TestDamagedFiles < Minitest::Test
  include RbCV

  CASCADE = <<~XML
    <?xml version="1.0"?>
    <opencv_storage><cascade>
    <stageType>BOOST</stageType><featureType>HAAR</featureType><height>20</height><width>20</width>
    <featureParams><maxCatCount>0</maxCatCount></featureParams>
    <stages><_><stageThreshold>0.5</stageThreshold><weakClassifiers><_>
    <internalNodes>1 0 0 0.5 -1 -2 0 0.5</internalNodes><leafValues>0.1 0.2 0.3</leafValues>
    </_></weakClassifiers></_></stages>
    <features><_><rects><_>2 7 16 4 -1.</_></rects></_></features>
    </cascade></opencv_storage>
  XML
  OLD_CASCADE = <<~XML
    <?xml version="1.0"?>
    <opencv_storage><cascade type_id="opencv-haar-classifier"><size>20 20</size><stages><_><trees><_><_>
    <feature><rects><_>2 7 16 4 -1.</_><_>2 9 16 2 2.</_></rects><tilted>0</tilted></feature>
    <threshold>0.5</threshold><left_node>1</left_node><right_val>0.8</right_val></_><_>
    <feature><rects><_>8 4 3 14 -1.</_><_>8 11 3 7 2.</_></rects><tilted>0</tilted></feature>
    <threshold>0.5</threshold><left_val>0.1</left_val><right_val>0.8</right_val>
    </_></_></trees><stage_threshold>0.5</stage_threshold><parent>-1</parent><next>-1</next></_></stages></cascade></opencv_storage>
  XML

  def with_file(name, content)
    Dir.mktmpdir do |dir|
      path = File.join(dir, name)
      File.write(path, content)
      yield path
    end
  end

  # Fails too if the text to replace is not there.
  def damage(text, from, new_text) = text.dup.tap { |copy| refute_nil copy.sub!(from, new_text), from.inspect }

  def assert_damaged(name, text, changes, &)
    with_file(name, text, &)
    changes.each do |change|
      error = assert_raises(RbCV::Error, change.inspect) { with_file(name, damage(text, *change), &) }
      assert_match(/damaged|header says/, error.message, change.inspect)
    end
  end

  def test_size_of_matrices
    ["rows: 5\n   cols: -1", "rows: 1\n   cols: 3", "sizes: [2, -1, 2]", "sizes: [-2, -1]",
     "sizes: [65536, 65536, 65536, 65536]", "rows: 1\n   cols: 1e308"].each do |size|
      text = "%YAML:1.0\n---\nmat: !!opencv-matrix\n   #{size}\n   dt: d\n   data: [1., 2.]\n"
      FileStorage.open(text, FileStorage::READ | FileStorage::MEMORY) do |file|
        assert_raises(RbCV::Error, size) { file["mat"].mat }
        assert_raises(RbCV::Error, size) { ORB.new.read(file.root) }
      end
    end
  end

  def test_header_of_point_clouds
    text = "ply\nformat ascii 1.0\nelement vertex 1\n#{%w[x y z].map do |axis|
      "property float #{axis}\n"
    end.join}end_header\n1 2 3\n"
    assert_damaged("cloud.ply", text, { "vertex 1" => "vertex 2000000000", "vertex 1\n" => "vertex -1\n" }) do |path|
      Mat.load_point_cloud(path)
    end
  end

  if CONTRIB_MODULES.include?(:xobjdetect)
    def detect(path) = CascadeClassifier.new(path).detect_multi_scale(Mat.new(40, 40))

    def test_cascades
      changes = {
        ">1 0 0 0.5" => ">2 0 0 0.5", "-1 -2 0 0.5" => "1 -2 0 0.5", "-1 -2" => "-1 -3", "0 0.5 -1" => "7 0.5 -1",
        "0.2 0.3" => "0.2", "2 7 16 4" => "2 7 -16 4", "7 16 4 -1." => "7 1e308 4 -1.", "Count>0" => "Count>32",
        "<_>2 7 16 4 -1.</_>" => "<_>2 7 16 4 -1.</_>" * 4
      }
      assert_damaged("cascade.xml", CASCADE, changes) { |path| detect(path) }
      changes = { "2 7 16 4 -1." => "2 7 1e308 4 -1.", "2 9 16 2 2." => "2 9 -16 2 2.",
                  "node>1<" => "node>5<", "<left_val>0.1</left_val>" => "<left_node>1</left_node>",
                  "<_>8 4 3 14 -1.</_>" => "<_>8 4 3 14 -1.</_>" * 3 }
      assert_damaged("old.xml", OLD_CASCADE, changes) { |path| detect(path) }
    end
  end

  if CONTRIB_MODULES.include?(:ml)
    def samples = Mat.from_array(Array.new(20) { |i| [i, (i * 7) % 5] }, CV_32FC1)
    def labels = Mat.from_array(Array.new(20) { |i| [i / 10] }, CV_32SC1)

    def saved(model)
      Dir.mktmpdir do |dir|
        model.save(File.join(dir, "model.yml"))
        File.read(File.join(dir, "model.yml"))
      end
    end

    def assert_model(model, changes, **options)
      assert_damaged("model.yml", saved(model), changes) do |path|
        expected = model.predict(samples, **options).results
        assert_equal expected, model.class.load(path).predict(samples, **options).results
      end
    end

    def test_trees
      model = ML::DTrees.new
      model.max_depth = 3
      model.cv_folds = 0
      model.train(samples, ML::ROW_SAMPLE, labels)
      assert_model model,
                   { /var: ?\d+/ => "var: 2", /norm_class_idx: ?\d+/ => "norm_class_idx: 9",
                     /var_all: ?\d+/ => "var_all: 0" }
    end

    def test_support_vectors
      model = ML::SVM.new
      model.train(samples, ML::ROW_SAMPLE, labels)
      assert_model model, { "class_count: 2" => "class_count: 3", /index: \[ \d+/ => "index: [ 99",
                            /sv_count: \d+/ => "sv_count: 99",
                            "var_count: 2" => "var_count: 3" }
    end

    def test_other_models
      assert_model ML::NormalBayesClassifier.new.tap { |m| m.train(samples, ML::ROW_SAMPLE, labels) },
                   { /avg:\n\s+- !!opencv-matrix/ => "avg:\n      - 1\n      - !!opencv-matrix",
                     "var_all: 2" => "var_all: 1" }
      assert_model ML::KNearest.new.tap { |m| m.train(samples, ML::ROW_SAMPLE, labels) }, { "dt: f" => "dt: i" }
    end
  end
end
