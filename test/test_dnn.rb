# frozen_string_literal: true

require_relative "test_helper"
require_relative "fuzz_usual"

class TestDNN < Minitest::Test
  include RbCV
  include FuzzUsual

  def bgr = Mat.new(8, 8, CV_8UC3).rectangle([0, 0], [8, 8], [10, 200, 30], FILLED)

  def test_forward
    network = net
    network.set_input(bgr.blob_from_image)
    scores = network.forward

    assert_equal [1, 3], scores.shape
    assert_equal [[10.0, 200.0, 30.0]], scores.to_a
    assert_equal ["y"], network.unconnected_out_layers_names
    refute_empty network
  end

  def test_the_result_does_not_change_with_the_next_call
    network = net
    network.set_input(bgr.blob_from_image)
    first = network.forward
    network.set_input(bgr.blob_from_image(2))
    second = network.forward

    assert_equal [[10.0, 200.0, 30.0]], first.to_a
    assert_equal [[20.0, 400.0, 60.0]], second.to_a
  end

  def test_blobs
    blob = bgr.blob_from_image(0.5, [4, 6], [2, 0, 0], true)

    assert_equal [1, 3, 6, 4], blob.shape
    images = Mat.blob_from_images([bgr, bgr], 1, [6, 4]).images_from_blob
    assert_equal([[4, 6]] * 2, images.map { |image| image.shape.first(2) })
  end

  def test_classification
    model = DNN::ClassificationModel.new(net)
    model.set_input_params(1.0, [8, 8])

    assert_equal({ class_id: 1, confidence: 200.0 }, model.classify(bgr).to_h)
  end

  # The channels are the positions in the text, and the brightest column is the letter.
  def test_text_in_parts_of_an_image
    model = DNN::TextRecognitionModel.new(DNN.read_net_from_onnx_buffer(Onnx.maximum([1, 3, 1, 4], [0])))
    model.set_input_params(1.0, [4, 1])
    model.vocabulary = %w[a b c]
    model.decode_type = "CTC-greedy"
    none = [0, 0, 0]
    a = [9, 0, 0]
    b = [0, 9, 0]
    c = [0, 0, 9]
    image = Mat.from_array([[none, a, b, c, none, b, a, c]], CV_8UC3)

    assert_equal %w[abc bac], model.recognize(image, [[0, 0, 4, 1], [4, 0, 4, 1]])
    assert_raises(RbCV::Error) { model.recognize(image, [[6, 0, 4, 1]]) }
  end

  # These crashed, or took all the memory.
  def test_trackers_reject_boxes_outside_the_image
    [TrackerVit.new(net), TrackerNano.new(net, net)].each do |tracker|
      [[-2**31, 0, 10, 10], [0, 2**24, 10, 10], [0, 0, 0, 10], [0, 0, 1000, 10], [8, 0, 5, 5]].each do |box|
        assert_raises(ArgumentError) { tracker.init(bgr, box) }
      end
    end
  end

  def test_a_model_and_its_network_are_one_object_to_threads
    network = net
    model = DNN::ClassificationModel.new(network)
    model.set_input_params(1.0, [8, 8])
    errors = Queue.new
    threads = Array.new(4) do |i|
      Thread.new do
        200.times do
          i.even? ? model.predict(bgr) : network.layer_names
        rescue RbCV::Error => e
          errors << e.message
        end
      end
    end
    threads.each(&:join)

    # Either a clean result or this error, and never a crash.
    assert(Array.new(errors.size) { errors.pop }.all?(/another thread/))
  end

  def test_layers
    network = DNN::Net.new
    weights = floats([[1, 2], [3, 4]])
    network.add_layer_to_prev("ip", "InnerProduct", CV_32FC1, { num_output: 2, bias_term: false, blobs: [weights] })
    network.set_input(floats([[1, 10]]))

    assert_equal [[21.0, 43.0]], network.forward.to_a
    assert_equal "InnerProduct", network.layer("ip").type
    assert_equal [[1.0, 2.0], [3.0, 4.0]], network.param("ip").to_a
  end

  def test_non_maximum_suppression
    boxes = [[0, 0, 10, 10], [1, 1, 10, 10], [50, 50, 5, 5]]

    assert_equal [0, 2], DNN.nms_boxes(boxes, [0.9, 0.8, 0.7], 0.5, 0.4)
    assert_raises(RbCV::Error) { DNN.nms_boxes(boxes, [0.9], 0.5, 0.4) }
  end

  def test_files_that_are_no_models
    assert_raises(RbCV::Error) { DNN.read_net("/nonexistent.onnx") }
    assert_raises(RbCV::Error) { DNN.read_net_from_onnx_buffer("abc") }
    assert_raises(RbCV::Error) { ALIKED.new("/nonexistent.onnx") }
  end
end
