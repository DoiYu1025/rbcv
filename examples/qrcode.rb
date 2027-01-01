# frozen_string_literal: true

# Reads the QR codes in an image, or makes one from a text.
#
# Usage: ruby examples/qrcode.rb INPUT
#        ruby examples/qrcode.rb --encode TEXT OUTPUT
# Image: https://raw.githubusercontent.com/opencv/opencv_extra/5.x/testdata/cv/qrcode/link_ocv.jpg
require "rbcv"

case ARGV
in ["--encode", text, output]
  code = RbCV::QRCodeEncoder.new.encode(text)
  # One pixel for each square is too small for most readers.
  code.resize(fx: 8, fy: 8, interpolation: :nearest).imwrite(output)
  puts "-> #{output}"
in [input]
  found = RbCV::QRCodeDetector.new.detect_and_decode_multi(RbCV::Mat.imread(input))
  abort "No QR code found" unless found
  found.texts.each { |text| puts text.empty? ? "(not readable)" : text }
else
  abort "Usage: ruby #{$PROGRAM_NAME} INPUT\n       ruby #{$PROGRAM_NAME} --encode TEXT OUTPUT"
end
