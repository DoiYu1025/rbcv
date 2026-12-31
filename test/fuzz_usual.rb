# frozen_string_literal: true

require_relative "onnx"

# Calls that succeed. test/fuzz.rb replaces a part of their arguments, which
# gets deeper into OpenCV than arguments made from nothing.
module FuzzUsual
  include RbCV

  module_function

  def floats(rows, type = CV_32FC1) = Mat.from_array(rows, type)

  def texture(width = 80, height = 60, seed: 1, detail: 20)
    bytes = Random.new(seed).bytes(detail * detail)
    Mat.from_binary(bytes, detail, detail, CV_8UC1).resize([width, height], interpolation: INTER_CUBIC)
  end

  def color = texture.cvt_color(COLOR_GRAY2BGR)
  def camera(type = CV_64FC1) = floats([[90, 0, 40], [0, 90, 30], [0, 0, 1]], type)
  def distortion = floats([[0, 0, 0, 0]], CV_64FC1)
  def identity(size, type = CV_64FC1) = floats(Array.new(size) { |y| Array.new(size) { |x| x == y ? 1 : 0 } }, type)
  def vector(*numbers) = floats(numbers.map { |v| [v] }, CV_64FC1)

  VIEWS = [[[0.1, 0.2, 0], [-2, -1.5, 8]], [[-0.3, 0.1, 0.1], [-2, -2, 9]], [[0.2, -0.4, 0], [-2, -1, 8]]].freeze

  def grid = floats((0...4).flat_map { |y| (0...5).map { |x| [[x, y, 0]] } }, CV_32FC3)

  def views
    VIEWS.map do |rotation, translation|
      projected = grid.project_points(vector(*rotation), vector(*translation), camera, distortion)
      projected.image_points.add(0, nil, CV_32FC1)
    end
  end

  def poses = [VIEWS.map { |r, _| vector(*r).rodrigues.rotation }, VIEWS.map { |_, t| vector(*t) }]

  def depth
    floats(Array.new(60) { |y| Array.new(80) { |x| 2 + (0.3 * Math.sin(x * 0.15)) + (0.2 * Math.cos(y * 0.2)) } })
  end

  def cloud = floats((0...60).map { |i| [[(i % 8) * 0.1, (i / 8) * 0.1, Math.sin(i) * 0.05]] }, CV_32FC3)
  def ups = floats(Array.new(60) { [[0, 0, 1]] }, CV_32FC3)
  def triangle = [floats([[[-1, -1, 0]], [[1, -1, 0]], [[0, 1, 0]]], CV_32FC3), floats([[[0, 1, 2]]], CV_32SC3)]
  def exposures = [0.5, 1.0, 2.0].map { |scale| color.convert_scale_abs(scale) }
  def times = floats([[0.5], [1], [2]])

  def square(board, left, top) = board.rectangle([left, top], [left + 13, top + 13], 0, FILLED)

  def chessboard
    board = Mat.new(100, 120)
    board.rectangle([0, 0], [120, 100], 255, FILLED)
    5.times { |y| ((y % 2)...6).step(2) { |x| square(board, 20 + (x * 14), 15 + (y * 14)) } }
    board.resize([360, 300])
  end

  def dictionary = Aruco.predefined_dictionary(Aruco::DICT_4X4_50)
  def board = Aruco::CharucoBoard.new([5, 4], 40, 30, dictionary)
  def charts = board.generate_image([300, 240], 10)
  def net = DNN.read_net_from_onnx_buffer(Onnx.channel_means)
  def heat = DNN.read_net_from_onnx_buffer(Onnx.positive)
  def image = color.resize([8, 8])
  def odometry_settings = OdometrySettings.new.tap { |s| s.camera_matrix = camera(CV_32FC1) }
  def prepared_net = net.tap { |n| n.set_input(image.blob_from_image) }

  def volume_settings(type)
    settings = VolumeSettings.new(type)
    settings.camera_integrate_intrinsics = settings.camera_raycast_intrinsics = camera(CV_32FC1)
    settings.integrate_width = settings.raycast_width = 80
    settings.integrate_height = settings.raycast_height = 60
    settings.depth_factor = 1.0
    settings
  end

  def volume(type)
    volume = Volume.new(type, volume_settings(type))
    colors = [Mat.new(60, 80, CV_32FC4)] if type == VOLUME_TYPE_COLOR_TSDF
    volume.integrate(depth, *colors, identity(4))
    volume
  end

  def tracked = TrackerMIL.new.tap { |t| t.init(texture, [20, 20, 20, 20]) }
  def scissors = Segmentation::IntelligentScissorsMB.new.tap { |s| s.apply_image(color).build_map([30, 30]) }

  def stitched
    wide = texture(600, 400, detail: 50).cvt_color(COLOR_GRAY2BGR)
    [wide.crop(0, 0, 400, 400), wide.crop(200, 0, 400, 400)]
  end

  # Two parts of a picture, as canvases want them: the images, their masks and their corners.
  def parts(type = CV_8UC3)
    wide = texture(160, 80, detail: 30).cvt_color(COLOR_GRAY2BGR).add(0, nil, type)
    [[wide.crop(0, 0, 100, 80), wide.crop(60, 0, 100, 80)], Array.new(2) { Mat.new(80, 100).add(255) }, PARTS]
  end
  PARTS = [[0, 0], [60, 0]].freeze
  PART_SIZES = [[100, 80], [100, 80]].freeze

  def features = Detail.compute_image_features(SIFT.new, parts.first)
  def pairs = Detail::BestOf2NearestMatcher.new.apply(features)

  def cameras
    [0, -0.3].map { |angle| Detail::CameraParams.new(100, 1, 50, 40, vector(0, angle, 0).rodrigues.rotation.add(0, nil, CV_32FC1)) }
  end

  def prepared(blender) = blender.tap { |b| b.prepare(PARTS, PART_SIZES) }

  def compensator(owner)
    images, masks, corners = parts
    owner.new.tap { |c| c.feed(corners, images, masks) }
  end

  def descriptors = Mat.new(50, 8, CV_32FC1).randu(0, 100)
  def index(algorithm = FLANN::FLANN_INDEX_KDTREE) = FLANN::Index.new(descriptors, { algorithm: algorithm })
  def animation = Animation.new(frames: [color, color.bitwise_not], durations: [100, 200])

  CALIBRATION = {
    calibrate_camera: -> { [RbCV, [[grid] * 3, views, [80, 60], camera, distortion, 1, [3, 10, 0.1]]] },
    calibrate_camera_ro: -> { [RbCV, [[grid] * 3, views, [80, 60], 4, camera, distortion, 0, [3, 10, 0.1]]] },
    stereo_calibrate: lambda {
      [RbCV, [[grid] * 3, views, views, camera, distortion, camera, distortion, [80, 60]]]
    },
    fisheye_calibrate: -> { [RbCV, [[grid] * 3, views, [80, 60], camera, distortion, 1, [3, 10, 0.1]]] },
    fisheye_stereo_calibrate: lambda {
      [RbCV, [[grid] * 3, views, views, camera, distortion, camera, distortion, [80, 60], 1, [3, 5, 0.1]]]
    },
    init_camera_matrix2d: -> { [RbCV, [[grid] * 3, views, [80, 60], 1.0]] },
    calibrate_hand_eye: -> { [RbCV, [*poses, *poses, 0]] },
    calibrate_robot_world_hand_eye: -> { [RbCV, [*poses, *poses, 0]] },
    calibrate_multiview: lambda {
      points = floats((0...4).flat_map { |y| (0...5).map { |x| [x, y, 0] } })
      [RbCV, [[points] * 3, [views, views], [[80, 60], [80, 60]], floats([[1, 1, 1], [1, 1, 1]], CV_8UC1),
              floats([[0], [0]], CV_8UC1), [], [], [], []]]
    },
    register_cameras: lambda {
      [RbCV, [[grid] * 3, [grid] * 3, views, views, camera, distortion, 0, camera, distortion, 0, nil, nil]]
    },
    stereo_rectify: lambda {
      [Mat, [camera, distortion, camera, distortion, [80, 60], identity(3), vector(-1, 0, 0)]]
    },
    solve_pnp: -> { [grid, [views.first, camera, distortion]] },
    solve_pnp_ransac: -> { [grid, [views.first, camera, distortion]] },
    find_chessboard_corners: -> { [chessboard, [[5, 4], 3]] },
    find_chessboard_corners_sb: -> { [chessboard, [[5, 4], 0]] },
    find_chessboard_corners_sb_with_meta: -> { [chessboard, [[5, 4], 0]] },
    chessboard?: -> { [chessboard, [[5, 4]]] },
    find4_quad_corner_subpix: -> { [chessboard, [views.first, [3, 3]]] },
    estimate_chessboard_sharpness: -> { [chessboard, [[5, 4], views.first, 0.8, false]] },
    draw_chessboard_corners: -> { [color, [[5, 4], views.first, true]] },
    filter_speckles: -> { [texture.add(0, nil, CV_16SC1), [0, 10, 16]] },
    validate_disparity: -> { [texture.add(0, nil, CV_16SC1), [texture.add(0, nil, CV_16SC1), 0, 16]] },
    reproject_image_to3d: -> { [texture.add(0, nil, CV_16SC1), [identity(4), true, -1]] }
  }.freeze

  OBJDETECT = {
    encode: -> { [QRCodeEncoder.new, ["hello"]] },
    encode_structured_append: lambda {
      [QRCodeEncoder.new(QRCodeEncoder::Params.new(structure_number: 2)), ["hello world"]]
    },
    decode: -> { [QRCodeDetector.new, [chessboard, floats([[[10, 10], [90, 10], [90, 90], [10, 90]]], CV_32FC2)]] },
    decode_multi: lambda {
      [QRCodeDetector.new, [chessboard, floats([[[10, 10], [90, 10], [90, 90], [10, 90]]], CV_32FC2)]]
    },
    detect_markers: -> { [Aruco::ArucoDetector.new(dictionary), [charts]] },
    detect_board: -> { [Aruco::CharucoDetector.new(board), [charts, [], nil]] },
    detect_diamonds: lambda {
      # A diamond is a board of this size.
      three = Aruco::CharucoBoard.new([3, 3], 40, 30, dictionary)
      [Aruco::CharucoDetector.new(three), [three.generate_image([300, 300], 10), [], nil]]
    },
    refine_detected_markers: lambda {
      found = Aruco::ArucoDetector.new(dictionary).detect_markers(charts)
      [Aruco::ArucoDetector.new(dictionary),
       [charts, board, found.corners, found.ids, found.rejected_img_points, camera, distortion]]
    },
    match_image_points: lambda {
      found = Aruco::ArucoDetector.new(dictionary).detect_markers(charts)
      [Aruco::GridBoard.new([5, 4], 40, 10, dictionary), [found.corners, found.ids]]
    },
    draw_detected_markers: lambda {
      found = Aruco::ArucoDetector.new(dictionary).detect_markers(charts)
      [charts, [found.corners, found.ids]]
    },
    draw_detected_corners_charuco: -> { [color, [views.first, floats((0...20).map { |i| [i] }, CV_32SC1)]] },
    draw_detected_diamonds: lambda {
      [color, [[floats([[[10, 10], [50, 10], [50, 50], [10, 50]]], CV_32FC2)], floats([[[1, 2, 3, 4]]], CV_32SC4)]]
    },
    generate_image: -> { [board, [[300, 240], 10, 1]] },
    generate_image_marker: -> { [dictionary, [7, 80, 1]] },
    identify: -> { [dictionary, [floats([[1, 0, 1, 0]] * 4, CV_8UC1), 0.6]] },
    distance_to_id: -> { [dictionary, [floats([[1, 0, 1, 0]] * 4, CV_8UC1), 3, true]] },
    process: lambda {
      [MCC::CCheckerDetector.new, [texture(200, 200).cvt_color(COLOR_GRAY2BGR), [[0, 0, 150, 150]], 1]]
    }
  }.freeze

  DEEP_NETWORK = {
    forward: -> { [prepared_net, ["y"]] },
    forward_and_retrieve: -> { [prepared_net, [["y"]]] },
    set_input: -> { [net, [image.blob_from_image, "x", 1.0, 0]] },
    layer_shapes: -> { [net, [[[1, 3, 8, 8]], [CV_32FC1], 0]] },
    flops: -> { [net, [[[1, 3, 8, 8]], [CV_32FC1]]] },
    memory_consumption: -> { [net, [[[1, 3, 8, 8]], [CV_32FC1]]] },
    add_layer: lambda {
      [DNN::Net.new, ["a", "InnerProduct", CV_32FC1,
                      { num_output: 2, bias_term: false, blobs: [identity(2, CV_32FC1)] }]]
    },
    add_layer_to_prev: -> { [DNN::Net.new, ["a", "ReLU", CV_32FC1, { negative_slope: 0.1 }]] },
    predict: -> { [DNN::Model.new(net).tap { |m| m.set_input_params(1.0, [8, 8]) }, [image]] },
    classify: -> { [DNN::ClassificationModel.new(net).tap { |m| m.set_input_params(1.0, [8, 8]) }, [image]] },
    detect: -> { [DNN::DetectionModel.new(net).tap { |m| m.set_input_params(1.0, [8, 8]) }, [image, 0.5, 0.1]] },
    segment: -> { [DNN::SegmentationModel.new(heat).tap { |m| m.set_input_params(1.0, [8, 8]) }, [image]] },
    estimate: -> { [DNN::KeypointsModel.new(heat).tap { |m| m.set_input_params(1.0, [8, 8]) }, [image, 0.5]] },
    detect_text_rectangles: lambda {
      model = DNN::TextDetectionModelDB.new(DNN.read_net_from_onnx_buffer(Onnx.maximum([1, 1, 64, 64], [0, 1])))
      model.set_input_params(1.0, [64, 64])
      model.binary_threshold = 100
      [model, [texture(64, 64)]]
    },
    recognize: lambda {
      model = DNN::TextRecognitionModel.new(DNN.read_net_from_onnx_buffer(Onnx.maximum([1, 3, 1, 4], [0])))
      model.set_input_params(1.0, [4, 1])
      model.vocabulary = %w[a b c]
      model.decode_type = "CTC-greedy"
      [model, [color]]
    },
    blob_from_image: -> { [color, [1.0, [20, 20], [1, 2, 3], true, true, CV_32FC1]] },
    blob_from_images: -> { [Mat, [[color, color], 1.0, [20, 20], [1, 2, 3], true, true, CV_32FC1]] },
    images_from_blob: -> { [color.blob_from_image, []] },
    nms_boxes: -> { [DNN, [[[0, 0, 10, 10], [1, 1, 10, 10], [30, 30, 5, 5]], [0.9, 0.8, 0.7], 0.5, 0.4, 1.0, 0]] },
    nms_boxes_batched: lambda {
      [DNN, [[[0, 0, 10, 10], [1, 1, 10, 10], [30, 30, 5, 5]], [0.9, 0.8, 0.7], [0, 1, 0], 0.5, 0.4, 1.0, 0]]
    },
    soft_nms_boxes: -> { [DNN, [[[0, 0, 10, 10], [1, 1, 10, 10]], [0.9, 0.8], 0.5, 0.4, 0, 0.5, 1]] }
  }.freeze

  VIDEO = {
    calc_optical_flow_pyr_lk: -> { [texture, [texture(seed: 2), views.first, nil, [9, 9], 2, [3, 5, 0.1], 0, 0.001]] },
    calc_optical_flow_farneback: -> { [texture, [texture(seed: 2), nil, 0.5, 2, 9, 2, 5, 1.1, 0]] },
    build_optical_flow_pyramid: -> { [texture, [[9, 9], 2, true, 4, 0, true]] },
    find_transform_ecc: -> { [texture, [texture, floats([[1, 0, 0], [0, 1, 0]]), MOTION_AFFINE, [3, 3, 0.1], nil, 5]] },
    find_transform_ecc_with_mask: -> { [texture, [texture, texture, texture, floats([[1, 0, 0], [0, 1, 0]])]] },
    calc: -> { [DISOpticalFlow.new, [texture, texture(seed: 2), nil]] },
    apply: -> { [BackgroundSubtractorMOG2.new.tap { |b| b.apply(color) }, [color, 0.1]] },
    init: -> { [TrackerMIL.new, [texture, [20, 20, 20, 20]]] },
    update: -> { [tracked, [texture]] },
    correct: -> { [KalmanFilter.new(2, 1), [floats([[1]])]] },
    predict: -> { [KalmanFilter.new(2, 1, 1), [floats([[1]])]] }
  }.freeze

  PHOTO = {
    inpaint: -> { [color, [texture, 3, INPAINT_NS]] },
    seamless_clone: -> { [color, [color, Mat.new(60, 80).rectangle([20, 20], [40, 40], 255, FILLED), [40, 30], 1]] },
    fast_nl_means_denoising: -> { [texture, [3.0, 5, 7]] },
    fast_nl_means_denoising_multi: -> { [Mat, [[texture] * 3, 1, 3, 3.0, 3, 5]] },
    denoise_tvl1: -> { [Mat, [[texture] * 2, 1.0, 5]] },
    process: lambda {
      responses = CalibrateDebevec.new(10).process(exposures, times)
      [MergeDebevec.new, [exposures, times, responses]]
    },
    build_map: -> { [scissors, [[30, 30]]] },
    contour: -> { [scissors, [[50, 30], false]] },
    apply_image_features: -> { [scissors, [texture, Mat.merge([depth, depth]), depth.normalize, color]] },
    correct_image: lambda {
      colors = Mat.from_array(Array.new(24) { |i| [[i / 24.0, (i % 5) / 5.0, (i % 7) / 7.0]] }, CV_64FC3)
      [CCM::ColorCorrectionModel.new(colors, CCM::COLORCHECKER_MACBETH).tap(&:compute), [color, true]]
    }
  }.freeze

  POINTS = {
    create_mesh_bpa: -> { [cloud, [ups, 0.2]] },
    remove_statistical_outliers: -> { [cloud, [5, 2.0]] },
    remove_radius_outliers: -> { [cloud, [0.2, 3]] },
    orient_normals_consistent: -> { [cloud, [ups, 5]] },
    save_mesh: -> { [cloud, ["/tmp/rbcv-fuzz/mesh.ply", [floats([[0, 1, 9]], CV_32SC1)], ups, cloud]] },
    save_point_cloud: -> { [cloud, ["/tmp/rbcv-fuzz/points.obj", ups, cloud]] },
    triangle_rasterize: lambda {
      vertices, indices = triangle
      [vertices, [indices, vertices, Mat.new(20, 20, CV_32FC3), Mat.new(20, 20, CV_32FC1).add(10.0),
                  floats([[1, 0, 0, 0], [0, 1, 0, 0], [0, 0, 1, -3], [0, 0, 0, 1]]), 1.0, 0.1, 10.0]]
    },
    triangle_rasterize_depth: lambda {
      vertices, indices = triangle
      [vertices, [indices, Mat.new(20, 20, CV_32FC1).add(10.0),
                  floats([[1, 0, 0, 0], [0, 1, 0, 0], [0, 0, 1, -3], [0, 0, 0, 1]]), 1.0, 0.1, 10.0]]
    },
    knn_search: -> { [Octree.create_with_resolution(0.1, cloud), [[0.1, 0.1, 0], 3]] },
    radius_nn_search: -> { [Octree.create_with_resolution(0.1, cloud, cloud), [[0.1, 0.1, 0], 0.2]] },
    create_with_resolution: -> { [Octree, [0.1, cloud, cloud]] },
    delete_point: -> { [Octree.create_with_resolution(0.1, cloud), [[0.1, 0.1, 0]]] },
    depth_to3d: -> { [depth, [camera, texture]] },
    depth_to3d_sparse: -> { [depth, [camera, floats([[[40, 30]]], CV_32FC2)]] },
    find_planes: -> { [depth.depth_to3d(camera), [nil, 20, 100, 0.01, 0.0, 0.0, 0.0, 0]] },
    register_depth: -> { [camera, [camera, distortion, identity(4), depth, [80, 60], true]] },
    warp_frame: -> { [depth, [color, texture, identity(4), camera]] },
    apply: -> { [RgbdNormals.new(60, 80, CV_32FC1, camera), [depth.depth_to3d(camera)]] },
    compute: lambda {
      [Odometry.new(ODOMETRY_TYPE_RGB_DEPTH, odometry_settings, ODOMETRY_ALGO_TYPE_COMMON),
       [depth, texture, depth, texture]]
    },
    integrate: -> { [Volume.new(VOLUME_TYPE_TSDF, volume_settings(VOLUME_TYPE_TSDF)), [depth, identity(4)]] },
    raycast: -> { [volume(VOLUME_TYPE_HASH_TSDF), [identity(4), 60, 80, camera]] },
    raycast_ex_color: -> { [volume(VOLUME_TYPE_COLOR_TSDF), [identity(4), 60, 80, camera]] },
    fetch_normals: -> { [volume(VOLUME_TYPE_TSDF), [cloud]] },
    process_frame: -> { [SLAM::VisualOdometry.new(ORB.new, BFMatcher.new(NORM_HAMMING), camera), [texture]] },
    stitch: -> { [Stitcher.new(Stitcher::SCANS), [stitched]] },
    compose_panorama: -> { [Stitcher.new(Stitcher::SCANS).tap { |s| s.estimate_transform(stitched) }, [stitched]] },
    warp: -> { [RotationWarper.new("spherical", 50.0), [color, camera(CV_32FC1), identity(3, CV_32FC1), 1, 2]] },
    warp_backward: lambda {
      warper = RotationWarper.new("plane", 50.0)
      warped = warper.warp(color, camera(CV_32FC1), identity(3, CV_32FC1), 1, 2).image
      [warper, [warped, camera(CV_32FC1), identity(3, CV_32FC1), 1, 2, [80, 60]]]
    },
    build_maps: -> { [RotationWarper.new("fisheye", 50.0), [[80, 60], camera(CV_32FC1), identity(3, CV_32FC1)]] }
  }.freeze

  STITCHING = {
    compute_image_features: -> { [Detail, [SIFT.new, *parts.first(2)]] },
    matches_graph_as_string: -> { [Detail, [%w[a b], pairs, 1.0]] },
    leave_biggest_component: -> { [Detail, [features, pairs, 1.0]] },
    wave_correct: -> { [Detail, [cameras.map(&:r), Detail::WAVE_CORRECT_HORIZ]] },
    calibrate_rotating_camera: -> { [Detail, [[pairs[1].h, pairs[2].h]]] },
    result_roi: -> { [Detail, [PARTS, PART_SIZES]] },
    result_roi_intersection: -> { [Detail, [PARTS, PART_SIZES]] },
    restore_image_from_laplace_pyr: lambda {
      image = parts(CV_16SC3).first.first
      [Detail, [[image, image.pyr_down]]]
    },
    normalize_using_weight_map: -> { [parts(CV_16SC3).first.first, [Mat.new(80, 100, CV_32FC1).add(2.0)]] },
    create_weight_map: -> { [parts[1].first, [0.5]] },
    create_weight_maps: -> { [Detail::FeatherBlender.new, parts.last(2)] },
    feed: lambda {
      blender = prepared([Detail::FeatherBlender.new, Detail::MultiBandBlender.new, Detail::Blender.create_default(0)].sample)
      images, masks, corners = parts(CV_16SC3)
      [blender, [images.last, masks.last, corners.last]]
    },
    blend: lambda {
      images, masks, corners = parts(CV_16SC3)
      [prepared(Detail::MultiBandBlender.new).tap { |b| b.feed(images.last, masks.last, corners.last) }, []]
    },
    process: lambda {
      images, masks, corners = parts(CV_16SC3)
      [prepared(Detail::Timelapser.create_default(0)), [images.last, masks.last, corners.last]]
    },
    find: lambda {
      finder = [Detail::DpSeamFinder.new("COLOR_GRAD"), Detail::GraphCutSeamFinder.new("COST_COLOR_GRAD"),
                Detail::SeamFinder.create_default(Detail::SeamFinder::VORONOI_SEAM)].sample
      images, masks, corners = parts(CV_32FC3)
      [finder, [images, corners, masks]]
    },
    apply: lambda {
      kinds = [Detail::BundleAdjusterRay, Detail::BundleAdjusterReproj, Detail::BundleAdjusterAffinePartial,
               Detail::BundleAdjusterAffine, Detail::HomographyBasedEstimator, Detail::AffineBasedEstimator]
      estimator = kinds.sample.new
      if estimator.is_a?(Detail::BundleAdjusterBase)
        estimator.conf_thresh = -1.0 # OpenCV does not trust images that are too similar
        estimator.term_criteria = [3, 5, 0.1]
      end
      [estimator, [features, pairs, cameras]]
    }
  }.freeze

  EXPOSURE = {
    feed: lambda {
      images, masks, corners = parts
      kinds = [Detail::GainCompensator, Detail::ChannelsCompensator, Detail::BlocksGainCompensator,
               Detail::BlocksChannelsCompensator]
      [kinds.sample.new, [corners, images, masks]]
    },
    apply: lambda {
      images, masks, corners = parts
      [compensator([Detail::GainCompensator, Detail::ChannelsCompensator, Detail::BlocksGainCompensator].sample),
       [1, corners.last, images.last, masks.last]]
    }
  }.freeze

  OTHERS = {
    build: lambda {
      [FLANN::Index.new, [descriptors, { algorithm: rand(7), trees: 2, branching: 4 }, rand(1..9)]]
    },
    knn_search: -> { [index([0, 1, 2, 3, 4, 5, 255].sample), [descriptors, 3, { checks: 20, sorted: true }]] },
    radius_search: -> { [index(rand(6)), [descriptors.crop(0, 0, 8, 1), 1000.0, 5, { eps: 0.5 }]] },
    load: lambda {
      path = "/tmp/rbcv-fuzz/index#{Process.pid}"
      saved = index(rand(6)).tap { |i| i.save(path) }
      [saved, [descriptors, path]]
    },
    emd: -> { [floats([[1, 0], [1, 1]]), [floats([[1, 2], [1, 3]]), DIST_L2, nil, 1.0]] },
    hu_moments: -> { [texture.moments, []] },
    build_mst: -> { [RbCV, [3, [MSTEdge.new(0, 1, 1), MSTEdge.new(1, 2, 5), MSTEdge.new(0, 2, 2)], rand(2)]] },
    reduce: -> { [texture, [ReduceParams.new(REDUCE_SUM, [rand(2)], true, CV_32FC1)]] },
    filter2d: -> { [texture, [identity(3), Filter2DParams.new(ddepth: CV_32FC1, scale: 2)]] },
    find_homography: -> { [views[0], [views[1], UsacParams.new(threshold: 2.0)]] },
    find_fundamental_mat: -> { [views[0], [views[1], UsacParams.new(threshold: 2.0)]] },
    put_text: -> { [color, ["Hello あ", [5, 40], [255, 0, 0], FontFace.new("sans"), 20, 400, PUT_TEXT_WRAP, 0..60]] },
    text_size: -> { [RbCV, [[80, 60], "Hello", [5, 40], FontFace.new("italic"), 20, 400, PUT_TEXT_WRAP, 0..60]] },
    "instance=": -> { [FontFace.new("sans"), [[VideoWriter.fourcc(*"wght".chars), 700 << 16]]] },
    imwrite: -> { [animation, ["/tmp/rbcv-fuzz/a#{Process.pid}#{%w[.gif .webp .png].sample}"]] },
    imencode: -> { [animation, [%w[.gif .webp .png].sample]] },
    imdecode: -> { [Animation, [animation.imencode(%w[.gif .webp .png].sample), 0, 2]] },
    radius_nn_search_with_colors: -> { [Octree.create_with_resolution(0.1, cloud, cloud), [[0.1, 0.1, 0], 0.2]] }
  }.freeze

  CALLS = [CALIBRATION, OBJDETECT, DEEP_NETWORK, VIDEO, PHOTO, POINTS, STITCHING, EXPOSURE,
           OTHERS].flat_map(&:to_a).freeze
end
