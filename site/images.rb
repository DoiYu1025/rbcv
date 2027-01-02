# frozen_string_literal: true

# Makes the images of the site: draws the inputs, and runs the code of the pages for the results.
#   bundle exec ruby -Ilib site/images.rb
require "rbcv"
require "stringio"
require "tmpdir"

# Draws the images of the site.
module SiteImages
  ROOT = __dir__
  IMAGES = "#{ROOT}/public/images".freeze
  OUTPUT = "#{ROOT}/output".freeze
  # The pages whose code writes images
  PAGES = %w[guide/getting-started examples/find-color examples/outlines examples/straighten-page].freeze

  module_function

  def code(page, language = nil)
    text = File.read([ROOT, language, "#{page}.md"].compact.join("/"), encoding: "UTF-8")
    text.scan(/^```ruby[^\n]*\n(.*?)^```/m).join("\n")
  end

  # Runs the code of a page in the current directory, and returns what it prints.
  def run(page, language = nil)
    stdout = $stdout
    $stdout = StringIO.new
    Object.new.instance_eval(code(page, language), "#{page}.md")
    $stdout.string
  ensure
    $stdout = stdout
  end

  def draw
    balls.imwrite("balls.png")
    shapes.imwrite("shapes.png")
    photo_of_page.imwrite("page.png")
  end

  # Brighter in the upper left corner than in the lower right one, as under a lamp
  def background(width, height, color)
    small = RbCV::Mat.new(2, 2, :cv_8uc3)
    [[[0, 0], 12], [[1, 0], 0], [[0, 1], 0], [[1, 1], -16]].each do |(x, y), light|
      small[x, y] = color.map { |value| (value + light).clamp(0, 255) }
    end
    small.resize([width, height], interpolation: :cubic)
  end

  BALLS = [[95, 95, 46, [50, 50, 215]], [235, 80, 36, [200, 120, 40]], [375, 110, 54, [60, 170, 70]],
           [165, 215, 52, [40, 190, 240]], [300, 235, 42, [45, 45, 205]], [430, 245, 34, [190, 110, 35]],
           [60, 250, 30, [70, 175, 80]]].freeze

  def balls
    image = background(480, 310, [216, 226, 232])
    shadow = image.dup
    BALLS.each { |x, y, radius, _| shadow.circle([x + 8, y + 12], radius, [150, 160, 168], :filled) }
    image = shadow.gaussian_blur([0, 0], 7)
    BALLS.each do |x, y, radius, color|
      image.circle([x, y], radius, color, thickness: :filled, line_type: :line_aa)
      shine = [x - (radius / 3), y - (radius / 3)]
      image.circle(shine, radius / 6, color.map do |value|
        value + ((255 - value) * 2 / 3)
      end, thickness: :filled, line_type: :line_aa)
    end
    image
  end

  def shapes
    image = background(480, 310, [235, 240, 242])
    ink = [92, 62, 48]
    image.circle([90, 90], 52, ink, thickness: :filled, line_type: :line_aa)
    image.rectangle([185, 45, 110, 80], ink, :filled)
    image.fill_poly([[[395, 35], [450, 130], [340, 130]]], ink, :line_aa)
    star = Array.new(10) do |i|
      angle = (i * Math::PI / 5) - (Math::PI / 2)
      radius = i.even? ? 62 : 26
      [(110 + (radius * Math.cos(angle))).round, (230 + (radius * Math.sin(angle))).round]
    end
    image.fill_poly([star], ink, :line_aa)
    image.ellipse([250, 225], [62, 34], -20, 0, 360, ink, thickness: :filled, line_type: :line_aa)
    image.fill_poly([[[345, 190], [400, 180], [450, 215], [430, 275], [360, 270]]], ink, :line_aa)
  end

  def sheet
    page = RbCV::Mat.new(560, 400, :cv_8uc3, color: [250, 252, 252])
    page.put_text("RbCV", [36, 84], :hershey_duplex, 1.9, [45, 30, 170], 3, :line_aa)
    page.line([36, 110], [364, 110], [45, 30, 170], 2, :line_aa)
    page.put_text("OpenCV for Ruby", [36, 158], :hershey_simplex, 0.95, [70, 60, 50], 2, :line_aa)
    lines(page, 36, 192, [300, 320, 270, 310, 180])
    page.rectangle([36, 350, 150, 160], [205, 170, 110], :filled)
    page.circle([111, 430], 46, [245, 235, 220], thickness: :filled, line_type: :line_aa)
    lines(page, 208, 356, [140, 120, 150, 90, 130])
  end

  # Gray bars instead of text
  def lines(page, left, top, widths)
    widths.each_with_index do |width, i|
      page.rectangle([left, top + (i * 28), width, 9], [185, 180, 175], :filled)
    end
    page
  end

  def photo_of_page
    size = [480, 480]
    corners = [[128, 52], [392, 92], [428, 432], [42, 372]]
    matrix = RbCV::Contour.new([[0, 0], [399, 0], [399, 559], [0, 559]]).get_perspective_transform(corners)
    desk = background(*size, [74, 98, 128])
    shadow = desk.dup.fill_convex_poly(corners.map { |x, y| [x + 8, y + 12] }, [38, 52, 70]).gaussian_blur([0, 0], 8)
    page = sheet.warp_perspective(matrix, size, flags: :linear)
    mask = RbCV::Mat.new(480, 480, :cv_8uc1).fill_convex_poly(corners, 255)
    page.copy_to(mask).add(shadow.copy_to(mask.bitwise_not))
  end
end

if $PROGRAM_NAME == __FILE__
  Dir.mktmpdir do |directory|
    Dir.chdir(directory) do
      SiteImages.draw
      SiteImages::PAGES.each do |page|
        output = SiteImages.run(page)
        File.write("#{SiteImages::OUTPUT}/#{File.basename(page)}.txt", output) unless output.empty?
      end
      FileUtils.cp(Dir["*.png"], SiteImages::IMAGES)
    end
  end
  puts Dir["#{SiteImages::IMAGES}/*.png"]
end
