# Only for rdoc and yard: the methods that ext/rbcv/rbcv.cpp defines by hand. Keep it in step with sig/rbcv.rbs.

module RbCV
  # Calls the block with the position when the user moves the trackbar.
  def self.create_trackbar(trackbar_name, window_name, value, count); end

  # Calls the block with event, x, y and flags. Without a block, the window stops reporting.
  def self.set_mouse_callback(window_name); end

  # Calls the block with the state. Only in OpenCV built with Qt.
  #
  # type: :push_button, :checkbox, :radiobox, :new_buttonbar. An Array combines several.
  def self.create_button(bar_name, type = :push_button, initial_button_state = false); end

  class Mat
    # A Mat filled with a color, or with 0.
    #
    # type: :cv_8uc3, :cv_32fc1 and so on
    def initialize(rows, cols, type = :cv_8uc1, color = nil); end

    # Reads raw pixels from a String.
    def self.from_binary(data, rows, cols, type = :cv_8uc1); end

    # Rows of numbers, or of one Array for each element if type has several channels.
    def self.from_array(rows, type); end

    # One point with Floats for each row: [[x, y], ...] or [[x, y, z], ...]
    def self.from_points(points); end

    # -1 if there are more than two dimensions; see shape.
    def rows; end

    # -1 if there are more than two dimensions; see shape.
    def cols; end

    # The same as cols.
    def width; end

    # The same as rows.
    def height; end

    # A Size
    def size; end

    # [rows, cols] or more dimensions, without the channels
    def shape; end

    def channels; end

    # The value of a constant such as RbCV::CV_8UC3
    def type; end

    def empty?; end

    def dup; end

    # Whether other has the same shape, type and values. See compare for a result for each element.
    def ==(other); end

    # The raw pixels
    def to_binary; end

    # The reverse of from_array
    def to_a; end

    # A copy of a part: crop(x, y, width, height) or crop(rect)
    def crop(x, y, width, height); end

    # A copy whose elements have another type and the values value * alpha + beta. The channels stay as they are.
    def convert_to(rtype, alpha = 1, beta = 0); end

    # One number for each channel
    def [](x, y); end

    # One number for all channels, or one for each
    def []=(x, y, color); end

    # Sets all pixels, or those where the mask is not 0. Returns self.
    def fill(color, mask = nil); end
  end

  class Contour
    # points: [[x, y], ...] with Integers
    def initialize(points); end

    # An Array of Point
    def to_a; end

    # The number of points
    def size; end

    def dup; end
  end

  class FileNode
    # The nodes of a list or a map
    def children; end

    # A number, a String, a Mat, an Array, a Hash with Strings as keys, or nil for a node that does not exist
    def value; end
  end
end
