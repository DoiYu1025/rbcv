# frozen_string_literal: true

# Writes small ONNX models, so that the tests need no downloads.
module Onnx
  FLOAT = 1

  module_function

  def varint(number)
    return [number].pack("C") if number < 128

    [(number & 127) | 128].pack("C") + varint(number >> 7)
  end

  # A field of a protobuf message.
  def field(number, value)
    return varint(number << 3) + varint(value) if value.is_a?(Integer)

    varint((number << 3) | 2) + varint(value.bytesize) + value.b
  end

  def node(type, inputs, output, attributes = {})
    inputs.map { |name| field(1, name) }.join + field(2, output) + field(3, output) + field(4, type) +
      attributes.map { |name, value| field(5, field(1, name) + attribute(value)) }.join
  end

  # An integer, or a list of integers.
  def attribute(value)
    value.is_a?(Integer) ? field(3, value) + field(20, 2) : value.map { |v| field(8, v) }.join + field(20, 7)
  end

  # A constant.
  def tensor(name, shape, numbers)
    shape.map { |size| field(1, size) }.join + field(2, FLOAT) + field(8, name) + field(9, numbers.pack("e*"))
  end

  def value(name, shape)
    dimensions = shape.map { |size| field(1, field(1, size)) }.join
    field(1, name) + field(2, field(1, field(1, FLOAT) + field(2, dimensions)))
  end

  def model(nodes:, input:, output:, tensors: [])
    graph = nodes.map { |n| field(1, n) }.join + field(2, "graph") + tensors.map { |t| field(5, t) }.join +
            field(11, value(*input)) + field(12, value(*output))
    field(1, 8) + field(7, graph) + field(8, field(1, "") + field(2, 13))
  end

  # The mean of each channel, as the scores of a classifier: x is [1, 3, 8, 8] and y is [1, 3].
  def channel_means
    model(nodes: [node("GlobalAveragePool", ["x"], "pooled"), node("Flatten", ["pooled"], "y", "axis" => 1)],
          input: ["x", [1, 3, 8, 8]], output: ["y", [1, 3]])
  end

  # The largest value along some axes, which y no longer has.
  def maximum(shape, axes)
    kept = shape.reject.with_index { |_, i| axes.include?(i) }
    model(nodes: [node("ReduceMax", ["x"], "y", "axes" => axes, "keepdims" => 0)],
          input: ["x", shape], output: ["y", kept])
  end

  # Passes positive numbers on, as the picture of a segmentation: x and y are [1, 3, 8, 8].
  def positive(shape = [1, 3, 8, 8])
    model(nodes: [node("Relu", ["x"], "y")], input: ["x", shape], output: ["y", shape])
  end
end
