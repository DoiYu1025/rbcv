# frozen_string_literal: true

require_relative "test_helper"
require_relative "fuzz_usual"
require_relative "fuzz_usual_contrib"

# The modules of opencv_contrib. OpenCV can be built without them.
class TestContrib < Minitest::Test
  include RbCV
  include FuzzUsual

  def self.needs(*modules, &)
    missing = modules - CONTRIB_MODULES
    @count = @count.to_i + 1
    define_method("test_#{@count}_#{modules.first(3).join("_")}") do
      skip "OpenCV has no #{missing.join(", ")}" if missing.any?

      instance_exec(&)
    end
  end

  def box(left, top, size, value) = [[left, top], [left + size, top + size], value, FILLED]

  def test_missing_modules_have_no_methods
    assert_predicate CONTRIB_MODULES, :frozen?
    assert_equal CONTRIB_MODULES.include?(:ml), RbCV.const_defined?(:ML)
    assert_equal CONTRIB_MODULES.include?(:ximgproc), Mat.method_defined?(:thinning)
  end

  needs(:ml) do
    points = floats([[0.5, 0.5], [5.5, 5.5]])
    models.first(5).each do |kind|
      assert_equal [[0.0], [1.0]], trained(kind.new).predict(points).results.to_a, kind.name
    end
    results = trained(ML::KNearest.new).find_nearest(points, 3).results
    assert_equal [[0.0], [1.0]], results.to_a
    error = assert_raises(RbCV::Error) { ML::DTrees.new.save("trees.xml") }
    assert_match(/not trained/, error.message)
    assert_raises(ArgumentError) { ML::SVM.new.train_auto(samples, ML::ROW_SAMPLE, Mat.new(0, 0, CV_32SC1), 2) }
  end

  needs(:ml) do
    Dir.mktmpdir do |dir|
      path = File.join(dir, "svm.yml")
      trained(ML::SVM.new).save(path)
      assert_equal [[1.0]], ML::SVM.load(path).predict(floats([[5.5, 5.5]])).results.to_a
    end
  end

  needs(:face) do
    model = Face::LBPHFaceRecognizer.new
    model.train(faces, face_labels)
    assert_equal({ label: 0, confidence: 0.0 }, model.predict(faces[0]).to_h)
    assert_equal 1, model.predict_label(faces[1])
  end

  needs(:ximgproc) do
    assert_operator Mat.new(20, 20).rectangle([5, 2], [9, 18], 255, FILLED).thinning.count_non_zero, :<=, 17
    superpixels = XImgProc::SuperpixelSLIC.new(color, XImgProc::SLICO, 10)
    superpixels.iterate(3)
    assert_equal superpixels.number_of_superpixels - 1, superpixels.labels.min_max_loc.max_val

    # OpenCV erased the lines from the image.
    edges = Mat.new(100, 100).rectangle([20, 20], [60, 60], 255)
    before = edges.dup
    XImgProc::FastLineDetector.new(canny_aperture_size: 0).detect(edges)
    assert_equal before, edges
    segments = XImgProc::FastLineDetector.new.detect(Mat.new(100, 100).rectangle(*box(20, 20, 40, 255)))
    assert_equal 4, segments.size
    canvas = Mat.new(100, 100, CV_8UC3)
    assert_same canvas, XImgProc::FastLineDetector.new.draw_segments(canvas, segments)
    refute_equal Mat.new(100, 100, CV_8UC3), canvas
  end

  # OpenCV blurs the image that it was given.
  needs(:ximgproc) do
    image = lines
    before = image.to_binary
    drawing = XImgProc::EdgeDrawing.new
    drawing.detect_edges(image)
    drawing.detect_ellipses

    assert_equal before, image.to_binary
    assert_instance_of LineSegment, drawing.detect_lines.first
  end

  needs(:ximgproc) do
    image = Mat.new(200, 200).ellipse([100, 90], [60, 30], 30, 0, 360, 255, thickness: FILLED)
    drawing = XImgProc::EdgeDrawing.new.detect_edges(image)
    [image.find_ellipses.first.box, drawing.detect_ellipses.first].each do |box|
      assert_in_delta 100, box.center.x, 2
      assert_in_delta 90, box.center.y, 2
      # Either axis can come first.
      assert_in_delta(*(box.size.width > box.size.height ? [30, box.angle % 180] : [120, box.angle % 180]), 4)
      assert_in_delta 120, [box.size.width, box.size.height].max, 6
      assert_in_delta 60, [box.size.width, box.size.height].min, 6
    end
    circle = Mat.new(100, 100).circle([50, 40], 20, 255, thickness: FILLED)
    size = XImgProc::EdgeDrawing.new.detect_edges(circle).detect_ellipses.first.size
    assert_equal size.width, size.height
    assert_in_delta 40, size.width, 2
  end

  # OpenCV looks for the difference between black and white after the end of its table.
  needs(:ximgproc) do
    image = Mat.new(9, 9, CV_8UC3).rectangle([4, 0], [4, 8], [255, 255, 255], FILLED)
    result = image.anisotropic_diffusion(0.1, 0.02, 5)

    assert_equal [[254, 255, 255], [0, 0, 0]], [result[4, 4], result[3, 4]]
    assert_equal [255, 255, 255], image[4, 4]
  end

  needs(:img_hash, :quality) do
    hash = ImgHash::PHash.new
    assert_equal 0.0, hash.compare(hash.compute(color), hash.compute(color.add(2)))
    assert_equal [1, 8], color.average_hash.shape
    assert_in_delta 20 * Math.log10(255 / 3.0), Quality::QualityPSNR.compute(color, color.add(3)).value.first, 0.1
    assert_in_delta 1, Quality::QualitySSIM.compute(color, color).value.first
  end

  needs(:intensity_transform, :fuzzy, :xphoto) do
    gamma = Mat.from_array([[0, 64, 255]], CV_8UC1).intensity_transform_gamma_correction(0.5)
    assert_equal [[0, 128, 255]], gamma.to_a

    mask = Mat.new(60, 80).add(255).rectangle(*box(20, 20, 4, 0))
    damaged = Mat.new(60, 80).add(100).rectangle(*box(20, 20, 4, 0))
    assert_equal [100.0], damaged.ft_inpaint(mask, 2, FT::LINEAR, FT::MULTI_STEP)[21, 21]
    # OpenCV never returned.
    assert_raises(ArgumentError) { damaged.ft_inpaint(Mat.new(*mask.shape), 2, FT::LINEAR, FT::MULTI_STEP) }

    balanced = XPhoto::GrayworldWB.new.balance_white(Mat.new(20, 20, CV_8UC3).add([50, 100, 150]))
    balanced[3, 3].each { |value| assert_in_delta 50, value, 1 }
  end

  needs(:text) do
    # OpenCV read outside the channel.
    assert_raises(ArgumentError) { color.er_grouping(texture, [[[1000, 0]]]) }
    # On ARM, OpenCV never returned, because an edge has no direction.
    row = [1, 1, 1, 0, 0, 1, 1, 0, 0, 1, 0, 0, 0, 0, 0, 1, 0, 0, 1, 0, 0, 1, 0, 1, 1, 0, 0, 1, 1, 1, 1, 1]
    stripes = Mat.from_array([row.map { |bit| [bit * 255] * 3 }], CV_8UC3)
    if RUBY_PLATFORM.match?(/arm64|aarch64/)
      assert_raises(RbCV::Error) { stripes.detect_text_swt(true) }
    else
      assert_empty stripes.detect_text_swt(true).rects
    end
  end

  needs(:tracking) do
    # OpenCV read the first of no features.
    nothing = TrackerCSRT::Params.new(use_hog: false, use_color_names: false, use_gray: false)
    assert_raises(ArgumentError) { TrackerCSRT.new(nothing) }
    scene = texture(200, 160).cvt_color(COLOR_GRAY2BGR)
    [TrackerKCF, TrackerCSRT].each do |kind|
      tracker = kind.new
      tracker.init(scene.crop(0, 0, 160, 120), [60, 40, 40, 40])
      found = [3, 6, 9].map { |shift| tracker.update(scene.crop(shift, 0, 160, 120)) }.last
      found.to_a.zip([51, 40, 40, 40]) { |got, want| assert_in_delta want, got, 3, kind.name }
    end
  end

  needs(:optflow) do
    image = texture.gaussian_blur([7, 7], 2)
    moved = image.warp_affine(floats([[1, 0, 2], [0, 1, 1]]), [80, 60], border_mode: BORDER_REPLICATE)
    x, y, = Optflow::DualTVL1OpticalFlow.new.calc(image, moved, nil).crop(20, 20, 40, 20).mean
    assert_in_delta 2, x, 0.1
    assert_in_delta 1, y, 0.1
    # OpenCV reads outside the image unless it has 3 channels.
    assert_raises(ArgumentError) { image.calc_optical_flow_sf(moved, 2, 2, 3) }
  end

  needs(:bgsegm) do
    changed = color.rectangle(*box(20, 20, 20, [250, 0, 250]))
    [BgSegm::BackgroundSubtractorMOG, BgSegm::BackgroundSubtractorCNT].each do |kind|
      subtractor = kind.new
      still = color
      30.times { subtractor.apply(still) }
      assert_equal [[255], [0]], subtractor.apply(changed).then { |mask| [mask[30, 30], mask[5, 5]] }, kind.name
    end
  end

  needs(:reg) do
    image = texture.add(0, nil, CV_64FC1).gaussian_blur([9, 9], 2)
    moved = Reg::MapShift.new(vector(1, 2)).warp(image)
    map = Reg::MapperPyramid.new(Reg::MapperGradShift.new).calculate(image, moved)
    Reg::MapTypeCaster.to_shift(map).shift.to_a.flatten.zip([1, 2]) { |got, want| assert_in_delta want, got, 0.05 }
  end

  needs(:rgbd) do
    image = texture(320, 320).cvt_color(COLOR_GRAY2BGR)
    detector = Linemod.default_line
    added = detector.add_template([image], "a", Mat.new(320, 320).rectangle(*box(80, 80, 120, 255)))
    match = detector.match([image], 90).matches.first
    assert_equal [80, 80], [added.bounding_box.x, added.bounding_box.y]
    assert_equal ["a", 100.0], [match.class_id, match.similarity]
  end

  needs(:xfeatures2d) do
    detector = XFeatures2D::AKAZE.new
    found = detector.detect_and_compute(texture(160, 120), nil)
    refute_empty found.keypoints
    assert_equal [found.keypoints.size, 61], found.descriptors.shape
    assert_raises(ArgumentError) { detector.detect(Mat.new(2, 2)) }
  end

  needs(:structured_light, :phase_unwrapping) do
    pattern = gray_code
    assert_equal Point.new(3, 4), pattern.proj_pixel(pattern.generate, 3, 4)

    slope = Array.new(40) { |x| ((x * 0.3) + Math::PI).modulo(2 * Math::PI) - Math::PI }
    settings = PhaseUnwrapping::HistogramPhaseUnwrapping::Params.new(width: 40, height: 40)
    phase = PhaseUnwrapping::HistogramPhaseUnwrapping.new(settings).unwrap_phase_map(floats([slope] * 40))
    assert_in_delta 39 * 0.3, phase[39, 20].first - phase[0, 20].first, 0.001
  end

  needs(:ccalib, :shape, :signal, :plot) do
    projected = grid.omnidir_project_points(vector(0, 0, 0), vector(0, 0, 5), camera, 1.0, vector(0, 0, 0, 0))
    assert_equal [40.0, 30.0], projected.image_points[0, 0]
    assert_equal 0.0, HausdorffDistanceExtractor.new.compute_distance(shape_points, shape_points)
    assert_equal [1, 400], random(1, 200).resample_signal(8000, 16_000).shape
    assert_equal [400, 600], Plot::Plot2d.new(floats([[1, 5, 2]], CV_64FC1)).render.shape
  end

  needs(:wechat_qrcode) do
    code = QRCodeEncoder.new.encode("hello").resize([232, 232], interpolation: INTER_NEAREST)
    code = code.copy_make_border(30, 30, 30, 30, BORDER_CONSTANT, value: 255)
    assert_equal ["hello"], WeChatQRCode::WeChatQRCode.new.detect_and_decode(code).texts
  end

  # What OpenCV only does when it was built with OPENCV_ENABLE_NONFREE=ON.
  needs(:xfeatures2d, :xphoto, :rgbd) do
    calls = {
      surf: -> { XFeatures2D::SURF.new(100).detect_and_compute(texture(160, 120), nil).descriptors.cols },
      bm3d: -> { random(64, 64, CV_8UC1, 100, 120).bm3d_denoising(20).cols },
      durand: -> { XPhoto::TonemapDurand.new.process(random(32, 32, CV_32FC3, 0, 50)).cols },
      kinfu: -> { Kinfu::KinFu.new(kinfu_params).update(depths) }
    }
    if NONFREE
      assert_equal({ surf: 64, bm3d: 64, durand: 32, kinfu: true }, calls.transform_values(&:call))
    else
      calls.each { |name, call| assert_match(/NONFREE/, assert_raises(RbCV::Error, &call).message, name) }
    end
  end

  def assert_near(expected, actual, delta) = expected.zip(actual).each { |e, a| assert_in_delta e, a, delta }

  needs(:tracking) do
    legacy_trackers.each do |kind|
      tracker = kind.new
      assert_raises(RbCV::Error) { tracker.update(moving) }
      tracker.init(moving, TARGET)
      rect = 2.step(12, 2).map { |step| tracker.update(moving(step)) }.last
      assert_near [68, 56], [rect.x + (rect.width / 2), rect.y + (rect.height / 2)], 4
      assert_raises(ArgumentError) { tracker.update(Mat.new(20, 20, CV_8UC3)) }
      assert_raises(RbCV::Error) { tracker.init(moving, TARGET) }
    end
  end

  needs(:tracking) do
    given = Legacy::TrackerMOSSE.new
    trackers = Legacy::MultiTracker.new.add(given, moving, TARGET).add(Legacy::TrackerKCF.new, moving, [60, 50, 30, 30])
    found = trackers.update(moving(2))
    assert found.success
    assert_near [42, 32, 62, 52], found.rects.flat_map { |rect| [rect.x, rect.y] }, 3.0
    assert_equal found.rects, trackers.objects
    assert_match(/belongs to another/, assert_raises(RbCV::Error) { given.update(moving) }.message)

    tracker = Legacy.upgrade_tracking_api(Legacy::TrackerMedianFlow.new)
    assert_near [42, 32], tracker.init(moving, TARGET).update(moving(2)).to_a.first(2), 3
  end

  needs(:surface_matching) do
    scene = surface.transform_pc_pose(turn)
    pose = PPFMatch3D::ICP.new(100, 0.005, 2.5, 4).register_model_to_scene(surface, scene).pose
    assert_operator pose.subtract(turn).norm, :<, 0.02
    detector = PPFMatch3D::PPF3DDetector.new(0.05)
    assert_raises(RbCV::Error) { detector.match(scene) }
    found = detector.train_model(surface).match(scene, 0.1, 0.05).first(3)
    PPFMatch3D::ICP.new(100, 0.005, 2.5, 4).register_model_to_scene(surface, scene, found)
    assert_operator found.map { |f| f.pose.subtract(turn).norm }.min, :<, 0.1
  end

  needs(:surface_matching) do
    Dir.mktmpdir do |dir|
      path = File.join(dir, "cloud.ply")
      surface.write_ply(path)
      assert_operator PPFMatch3D.load_ply_simple(path, true).subtract(surface).norm(NORM_INF), :<, 1e-4
      # OpenCV waits for the end of the header forever.
      File.write(path, "ply\nformat ascii 1.0\n")
      assert_raises(RbCV::Error) { PPFMatch3D.load_ply_simple(path) }
    end
  end

  needs(:ximgproc) do
    image = Mat.new(80, 80, CV_32FC3).rectangle([20, 20], [60, 60], [1, 1, 1], FILLED)
    edges = edge_detector.detect_edges(image)
    assert_operator edges[20, 40].first, :>, edges[40, 40].first
    thin = edge_detector.edges_nms(edges, edge_detector.compute_orientation(edges))
    assert_operator thin.count_non_zero, :<, edges.count_non_zero
    boxes = XImgProc::EdgeBoxes.new
    boxes.min_box_area = 100
    outline = Mat.new(80, 80, CV_32FC1).rectangle([20, 20], [60, 60], 1)
    found = boxes.bounding_boxes(outline, edge_detector.compute_orientation(outline))
    assert_equal found.boxes.size, found.scores.cols
    assert_near [20, 20, 40, 40], found.boxes.first.to_a, 5
  end

  needs(:img_hash, :xfeatures2d, :hfs, :xphoto, :text) do
    [ImgHash::MarrHildrethHash, ImgHash::RadialVarianceHash].each do |kind|
      hash = kind.new
      first, same, other = [1, 1, 5].map { |seed| hash.compute(texture(200, 200, seed:)) }
      same, other = [same, other].map { |one| hash.compare(first, one) }
      refute_in_delta same, other, 0.1, kind.name
    end
    points = [KeyPoint.new([80, 60], 20)]
    { XFeatures2D::VGG.new(XFeatures2D::VGG::VGG_48) => [48, CV_32FC1],
      XFeatures2D::BoostDesc.new => [32, CV_8UC1] }.each do |kind, expected|
      descriptors = kind.compute(texture(160, 120), points).descriptors
      assert_equal expected, [descriptors.cols, descriptors.type]
    end
    halves = Mat.new(64, 96, CV_8UC3).rectangle([48, 0], [95, 63], [255, 255, 255], FILLED)
    segments = HFS::HfsSegment.new(64, 96).perform_segment_cpu(halves, false)
    refute_equal segments[20, 32], segments[80, 32]
    mask = Mat.new(64, 96).add(255).rectangle([20, 20], [28, 28], 0, FILLED)
    stained = halves.rectangle([20, 20], [28, 28], [0, 0, 255], FILLED)
    assert_equal [0, 0, 0], stained.xphoto_inpaint(mask, XPhoto::INPAINT_SHIFTMAP)[24, 24]
    refute_empty text.detect_text_swt(true).rects
  end

  needs(:xphoto) do
    whole = color.xphoto_inpaint(Mat.new(60, 80).add(255), XPhoto::INPAINT_SHIFTMAP)
    assert_equal color.to_a, whole.to_a
    # OpenCV wrote outside of images that it had to shrink.
    mask = Mat.new(610, 820).add(255).rectangle([800, 590], [819, 609], 0, FILLED)
    filled = color.resize([820, 610]).xphoto_inpaint(mask, XPhoto::INPAINT_SHIFTMAP)
    assert_equal [820, 610], [filled.cols, filled.rows]
  end

  needs(:xphoto) do
    Dir.mktmpdir do |dir|
      path = File.join(dir, "model.yml")
      write = lambda do |feature|
        FileStorage.open(path, FileStorage::WRITE) do |file|
          file.write("num_trees", 1)
          file.write("num_tree_nodes", 2)
          file.write("feature_idx", Mat.new(1, 8).add(feature))
          file.write("thresh_vals", Mat.new(1, 8, CV_32FC1))
          file.write("leaf_vals", Mat.new(1, 16, CV_32FC1).add(0.25))
        end
      end
      write.call(1)
      # The gains of green and red are twice that of blue.
      gray = Mat.new(9, 9, CV_8UC3).add([40, 40, 40])
      assert_equal [20, 40, 40], XPhoto::LearningBasedWB.new(path).balance_white(gray)[4, 4]
      write.call(2)
      assert_raises(RbCV::Error) { XPhoto::LearningBasedWB.new(path) }
      assert_raises(RbCV::Error) { XPhoto::LearningBasedWB.new("#{dir}/missing.yml") }
    end
  end

  # Arguments that crash OpenCV, or that it never finishes.
  needs(*%i[bioinspired fuzzy ximgproc xfeatures2d line_descriptor]) do
    {
      -> { Bioinspired::Retina.new([31, 31], false, 3, true, Float::INFINITY) } => /reduction_factor/,
      -> { Mat.new(9, 9, CV_32FC1).ft12d_inverse_ft(kernel, -1, 8) } => /size/,
      -> { color.bilateral_texture_filter(1, (2**31) - 1) } => /num_iter/,
      -> { XImgProc::SuperpixelLSC.new(Mat.new(10, 24), 20) } => /region_size/,
      -> { XFeatures2D::MSDDetector.new.detect(Mat.new(9, 9)) } => /too small/,
      -> { XFeatures2D::TBMR.new.detect(Mat.new(38, 38)) } => /multiples of 4/,
      -> { Bioinspired::Retina.new([32, 32]).run(Mat.new(33, 32)) } => /input size/,
      -> { XFeatures2D::BOWKMeansTrainer.new(2).add(Mat.new(3, 3)) } => /CV_32FC1/
    }.each { |call, message| assert_match message, assert_raises(ArgumentError, &call).message }
  end

  needs :optflow do
    # OpenCV writes the result to other memory than it returns when the points are in a column.
    points = floats([[[10, 10]], [[30, 20]]], CV_32FC2)
    found = color.calc_optical_flow_sparse_rlof(color, points, nil)
    assert_equal [points.to_a, [[1], [1]]], [found.next_pts.to_a, found.status.to_a]
    assert_equal points.to_a, Optflow::SparseRLOFOpticalFlow.new.calc(color, color, points, nil).next_pts.to_a
    small = Mat.new(39, 30, CV_8UC3)
    assert_raises(RbCV::Error) { small.calc_optical_flow_sparse_rlof(small, points, nil) }
    # On ARM, OpenCV wrote outside its memory.
    far = Mat.from_array([[[1e10, 5]]], CV_32FC2)
    assert_raises(ArgumentError) { color.calc_optical_flow_sparse_rlof(color, far, nil) }
  end

  # These crashed.
  needs :face do
    [Face::FacemarkAAM, Face::FacemarkLBF].each do |kind|
      facemark = kind.new
      assert_raises(RbCV::Error) { facemark.load_model("/nonexistent/model.yml") }
      Dir.mktmpdir do |dir|
        path = File.join(dir, "other.yml")
        File.write(path, "%YAML:1.0\n---\nnumber: 1\n")
        assert_match(/not a model/, assert_raises(RbCV::Error) { facemark.load_model(path) }.message)
      end
      assert_raises(RbCV::Error) { facemark.fit(color, [[1, 1, 20, 20]]) }
    end
    [[300, 1, 20, 20], [1, 1, 20, 0], [2**30, 2**30, 2**30, 2**30]].each do |face|
      assert_raises(ArgumentError) { Face::FacemarkLBF.new.fit(color, [face]) }
    end
  end

  needs :line_descriptor do
    # OpenCV wrote outside its memory, and something else crashed later.
    board = Mat.new(61, 61)
    (0..60).step(4) { |y| ((y % 8)..60).step(8) { |x| board.rectangle([x, y], [x + 3, y + 3], 255, FILLED) } }
    detector = LineDescriptor::BinaryDescriptor.new
    assert_match(/too many edges/, assert_raises(RbCV::Error) { detector.detect(board) }.message)
    triangle = Mat.new(200, 200).fill_poly([Contour.new([[20, 30], [170, 60], [90, 180]])], 255)
    assert_equal 3, detector.detect(triangle).size
  end

  needs :saliency do
    saliency = Saliency::StaticSaliencySpectralResidual.new
    saliency.image_height = -1
    assert_raises(ArgumentError) { saliency.compute_saliency(color) }
  end

  needs :ximgproc do
    empty = Mat.new(0, 3, CV_64FC4)
    [-> { empty.qconj }, -> { empty.qdft(0, true) }, -> { empty.qmultiply(empty) }].each do |call|
      assert_raises(ArgumentError, &call)
    end
    disparity = Mat.new(60, 80, CV_16SC1)
    assert_raises(ArgumentError) { disparity.compute_bad_pixel_percent(disparity, [(2**31) - 1, 0, 80, 60]) }
  end

  needs(*(CONTRIB_MODULES | [:ml])) do
    srand(1)
    CONTRIB_CALLS.each do |name, call|
      target, arguments = instance_exec(&call)
      target.public_send(name, *arguments)
    rescue RbCV::Error, ArgumentError => e
      flunk "#{name}: #{e.message}"
    end
  end

  # OpenCV uses the histograms of the last image again, which are too few for an image with more regions.
  needs(:ximgproc) do
    segmentation = XImgProc::Segmentation
    noise = Mat.from_binary(Random.new(3).bytes(40 * 40 * 3), 40, 40, CV_8UC3)
    strategy = segmentation::SelectiveSearchSegmentationStrategyColor.new
    search = segmentation::SelectiveSearchSegmentation.new.add_strategy(strategy)
    search.add_graph_segmentation(segmentation::GraphSegmentation.new(0.5, 1, 1))

    assert_equal 1, search.add_image(Mat.new(8, 8, CV_8UC3)).process.size
    assert_operator search.clear_images.add_image(noise).process.size, :>, 1000

    search.base_image = Mat.new(8, 8, CV_8UC3)
    search.switch_to_single_strategy.process
    search.clear_images.add_image(noise)
    assert_raises(ArgumentError) { search.process }
    assert_kind_of Array, search.clear_strategies.add_strategy(strategy).process
  end

  # OpenCV used to write before its memory, and something else crashed later.
  needs(:ml) do
    network = ML::ANN_MLP.new
    [(2**31) - 1, 2**30].each do |size|
      assert_raises(ArgumentError) { network.layer_sizes = Mat.from_array([[size, 3]], CV_32SC1) }
    end
    network.layer_sizes = Mat.from_array([[3, 4, 2]], CV_32SC1)

    assert_equal [3, 4, 2], network.layer_sizes.to_a.flatten
  end

  needs(:xfeatures2d) do
    image = Mat.new(39, 24, CV_8UC1, 9)
    points = [KeyPoint.new([12, 15], 7)]
    daisy = XFeatures2D::DAISY.new
    daisy.compute(image, points)
    daisy.q_radius = 5 # OpenCV used to read outside of the radii of the first call

    assert_equal [1, ((5 * 8) + 1) * 8], daisy.compute(image, points).descriptors.shape
    daisy.h = Mat.new(3, 3, CV_64FC1).set_identity
    assert_raises(ArgumentError) { daisy.compute(image, points) } # used to write outside of the descriptors
    daisy.interpolation = false

    assert_equal 1, daisy.compute(image, points).descriptors.rows
  end

  needs(:shape) do
    contour = Contour.new([[0, 0], [9, 0], [9, 9], [0, 9]])
    extractor = ShapeContextDistanceExtractor.new(-1, 7)
    assert_raises(ArgumentError) { extractor.compute_distance(contour, contour) } # used to write outside of its memory
    extractor.angular_bins = 12

    assert_in_delta 0, extractor.compute_distance(contour, contour)
  end
end
