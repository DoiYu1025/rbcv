# frozen_string_literal: true

# The calls of fuzz_usual.rb for the modules of opencv_contrib.
module FuzzUsual
  module_function

  def random(rows, cols, type = CV_32FC1, low = 0, high = 1) = Mat.new(rows, cols, type).randu(low, high)

  # Two groups of points that a line separates, and the number of their group.
  def samples = random(20, 2).add(floats(Array.new(20) { |i| [i % 2 * 5] * 2 }))
  def responses(type = CV_32SC1) = floats(Array.new(20) { |i| [i % 2] }, type)
  def floats_only?(kind) = [ML::ANN_MLP, ML::LogisticRegression, ML::SVMSGD].include?(kind)
  def training(type = CV_32SC1) = [samples, ML::ROW_SAMPLE, responses(type)]

  def trained(model)
    case model
    when ML::ANN_MLP
      model.layer_sizes = floats([[2, 4, 1]], CV_32SC1)
      model.set_activation_function(ML::ANN_MLP::SIGMOID_SYM)
    when ML::RTrees then model.term_criteria = [1, 5, 0]
    when ML::Boost then model.weak_count = 5
    end
    model.max_depth = 3 if model.is_a?(ML::DTrees)
    model.train(*training(floats_only?(model.class) ? CV_32FC1 : CV_32SC1))
    model
  end

  def models
    [ML::KNearest, ML::SVM, ML::NormalBayesClassifier, ML::RTrees, ML::Boost, ML::ANN_MLP, ML::LogisticRegression,
     ML::SVMSGD, ML::EM]
  end

  def faces = Array.new(4) { |i| texture(16, 16, seed: i, detail: 8) }
  def face_labels = floats([[0], [1], [0], [1]], CV_32SC1)
  def recognizer = [Face::LBPHFaceRecognizer, Face::EigenFaceRecognizer, Face::FisherFaceRecognizer].sample.new

  def lines = Mat.new(80, 80).rectangle([10, 10], [60, 60], 255, 2).line([5, 70], [70, 5], 200, 2)
  def key_lines = LineDescriptor::BinaryDescriptor.new.detect(lines)
  def line_descriptors = LineDescriptor::BinaryDescriptor.new.compute(lines, key_lines).last

  def kernel = FT.create_kernel(FT::LINEAR, 2, 1)

  # A cube and its triangles, in front of the camera.
  def cube = floats([-1, 1].product([-1, 1], [-1, 1]).map { |p| [p] }, CV_32FC3)

  def triangles
    floats([[0, 1, 3], [0, 3, 2], [4, 6, 7], [4, 7, 5], [0, 4, 5], [0, 5, 1], [2, 3, 7], [2, 7, 6], [0, 2, 6],
            [0, 6, 4], [1, 5, 7], [1, 7, 3]].map { |t| [t] }, CV_32SC3)
  end

  def pose = [vector(0.3, 0.4, 0), vector(0, 0, 8)]
  def cube_points = cube.project_points(*pose, camera, distortion).first
  def cube_image = color.draw_wireframe(cube_points, triangles, [255, 255, 255])

  def linemod = Linemod.default_line.tap { |d| d.add_template([linemod_image], "a", linemod_mask) }
  def linemod_image = texture(160, 160).cvt_color(COLOR_GRAY2BGR)
  def linemod_mask = Mat.new(160, 160).rectangle([20, 20], [120, 120], 255, FILLED)

  def gray_code = StructuredLight::GrayCodePattern.new(16, 8)

  def wave(size = 60)
    settings = { width: size, height: size, nbr_of_periods: 4, set_markers: false, method_id: StructuredLight::PSP }
    StructuredLight::SinusoidalPattern.new(StructuredLight::SinusoidalPattern::Params.new(**settings))
  end

  def outline(size = 20) = Contour.new([[0, 0], [size, 0], [size, size], [10, size + 5], [0, size]])
  def shape_points = floats([[[0, 0], [20, 0], [20, 20], [10, 25], [0, 20]]], CV_32FC2)
  def identity_matches = Array.new(5) { |i| DMatch.new(i, i, 0, 0) }

  def omnidir = [camera, vector(1.0), distortion]

  def omnidir_views
    [[0.1, 0.2, 0], [-0.3, 0.1, 0.1], [0.2, -0.3, 0]].map do |turn|
      grid.add(0, nil, CV_64FC3)
          .omnidir_project_points(vector(*turn), vector(-2, -1.5, 5), camera, 1.0, vector(0, 0, 0, 0)).first
    end
  end

  def flow_filters
    ric = XImgProc::RICInterpolator.new
    ric.k = 8
    ric.superpixel_nn_cnt = 40
    [XImgProc::EdgeAwareInterpolator.new, ric]
  end

  def detectors
    [XFeatures2D::AKAZE, XFeatures2D::KAZE, XFeatures2D::BRISK, XFeatures2D::AgastFeatureDetector,
     XFeatures2D::StarDetector, XFeatures2D::MSDDetector, XFeatures2D::HarrisLaplaceFeatureDetector, XFeatures2D::TBMR]
  end

  def extractors
    [XFeatures2D::AKAZE.new, XFeatures2D::KAZE.new, XFeatures2D::BRISK.new, XFeatures2D::FREAK.new, XFeatures2D::LATCH.new,
     XFeatures2D::LUCID.new, XFeatures2D::DAISY.new, XFeatures2D::BriefDescriptorExtractor.new,
     XFeatures2D::BEBLID.new(1.0), XFeatures2D::TEBLID.new(1.0)]
  end

  def key_points
    [[40, 30], [45, 32], [38, 28]].map { |p| KeyPoint.new(pt: p, size: 7, angle: 30, octave: 0, class_id: 0) }
  end

  def signature = XFeatures2D::PCTSignatures.new(50, 10).compute_signature(color)

  def superpixels
    [XImgProc::SuperpixelSLIC.new(color, XImgProc::SLICO, 10), XImgProc::SuperpixelLSC.new(color, 10)]
  end

  # Only OpenCV with OPENCV_ENABLE_NONFREE can make these.
  def kinfu_params(kind = Kinfu)
    params = kind == LargeKinfu ? kind::Params.hash_tsdf_params(true) : kind::Params.coarse_params
    params.frame_size = [80, 64]
    params.intr = floats([[70, 0, 40], [0, 70, 32], [0, 0, 1]])
    params.volume_dims = [32, 32, 32] if params.respond_to?(:volume_dims=)
    params.voxel_size = 0.1 if params.respond_to?(:voxel_size=)
    params.tsdf_trunc_dist = 0.3 if params.respond_to?(:tsdf_trunc_dist=)
    params
  end

  def depths = random(64, 80, CV_32FC1, 4000, 6000).gaussian_blur([9, 9], 3)
  def kinfu = Kinfu::KinFu.new(kinfu_params).tap { |k| k.update(depths) }

  # A classifier of characters, which text detection needs. It has learned random numbers.
  def text_classifier(features)
    path = File.join(Dir.tmpdir, "rbcv-text#{Process.pid}-#{features}.xml")
    unless File.exist?(path)
      model = ML::Boost.new.tap { |m| m.weak_count = 5 }
      model.train(random(40, features), ML::ROW_SAMPLE, floats(Array.new(40) { |i| [i % 2] }, CV_32SC1))
      model.save(path)
    end
    features == 4 ? Text.load_classifier_nm1(path) : Text.load_classifier_nm2(path)
  end

  NONFREE_CALLS = {
    bm3d_denoising: -> { [texture, [10.0, 4, 8]] },
    update: lambda {
      next [kinfu, [depths]] if rand(2).zero?

      next [LargeKinfu::LargeKinfu.new(kinfu_params(LargeKinfu)), [depths]] if rand(2).zero?

      [ColoredKinfu::ColoredKinFu.new(kinfu_params(ColoredKinfu)), [depths, texture(80, 64).cvt_color(COLOR_GRAY2BGR)]]
    },
    render: -> { [kinfu, []] },
    cloud: -> { [kinfu, []] },
    detect_and_compute: -> { [XFeatures2D::SURF.new(50), [texture, nil]] }
  }.freeze

  LEARNING = {
    train: lambda {
      model = models.sample
      type = floats_only?(model) ? CV_32FC1 : CV_32SC1
      next [trained(model.new), training(type)] unless rand(4).zero?

      [recognizer, [faces, face_labels]]
    },
    train_auto: -> { [ML::SVM.new, [*training, 2]] },
    find_nearest: -> { [trained(ML::KNearest.new), [samples, 3]] },
    predict_prob: -> { [trained(ML::NormalBayesClassifier.new), [samples, 0]] },
    get_votes: -> { [trained(ML::RTrees.new), [samples, 0]] },
    calc_error: -> { [trained(models.first(7).sample.new), [ML::TrainData.new(*training), false]] },
    train_em: -> { [ML::EM.new.tap { |m| m.clusters_number = 2 }, [samples]] },
    train_e: lambda {
      [ML::EM.new.tap { |m| m.clusters_number = 2 }, [samples.add(0, nil, CV_64FC1), floats([[0, 0], [5, 5]])]]
    },
    train_m: -> { [ML::EM.new.tap { |m| m.clusters_number = 2 }, [samples, random(20, 2)]] },
    predict2: -> { [trained(ML::EM.new), [samples.crop(0, 0, 2, 1)]] },
    get_decision_function: -> { [trained(ML::SVM.new), [0]] },
    get_weights: -> { [trained(ML::ANN_MLP.new), [1]] },
    get_sub_vector: -> { [ML::TrainData, [random(1, 9), floats([[1, 3]], CV_32SC1)]] },
    get_sub_matrix: -> { [ML::TrainData, [random(9, 9), floats([[1, 3]], CV_32SC1), ML::ROW_SAMPLE]] },
    predict: lambda {
      next [trained(models.sample.new), [samples, 0]] if rand(3).positive?

      [recognizer.tap { |r| r.train(faces, face_labels) }, [faces[0]]]
    },
    predict_label: -> { [recognizer.tap { |r| r.train(faces, face_labels) }, [faces[0]]] },
    predict_collect: lambda {
      [recognizer.tap { |r| r.train(faces, face_labels) }, [faces[0], Face::StandardCollector.new]]
    },
    update: -> { [Face::LBPHFaceRecognizer.new.tap { |r| r.train(faces, face_labels) }, [faces, face_labels]] },
    same?: -> { [Face::MACE.new(32).tap { |m| m.train(faces) }, [faces[0]]] },
    draw_facemarks: -> { [color, [views.first, [255, 0, 0]]] }
  }.freeze

  FILTERS = {
    dt_filter: -> { [color, [color, 10.0, 30.0, XImgProc::DTF_NC, 3]] },
    guided_filter: -> { [color, [color, 4, 100.0, -1, 1.0]] },
    am_filter: -> { [color, [color, 16.0, 0.2, true]] },
    joint_bilateral_filter: -> { [texture, [color, 5, 30.0, 5.0]] },
    bilateral_texture_filter: -> { [color, [3, 1]] },
    rolling_guidance_filter: -> { [color, [5, 25.0, 3.0, 2]] },
    fast_global_smoother_filter: -> { [color, [color, 100.0, 5.0, 0.25, 3]] },
    l0_smooth: -> { [color, [0.02, 2.0]] },
    ximgproc_edge_preserving_filter: -> { [color, [5, 20.0]] },
    covariance_estimation: -> { [texture.add(0, nil, CV_32FC1), [3, 3]] },
    fast_hough_transform: -> { [texture, [CV_32SC1, XImgProc::ARO_315_135, XImgProc::FHT_ADD, 1]] },
    find_ellipses: -> { [Mat.new(80, 80).ellipse([40, 40], [25, 15], 0, 0, 360, 255), []] },
    fourier_descriptor: -> { [outline, [32, 16]] },
    transform_fd: -> { [outline.fourier_descriptor(32, 16), [floats([[0, 0, 1, 0, 0]], CV_64FC1), true]] },
    contour_sampling: -> { [outline, [20]] },
    radon_transform: -> { [texture, [5.0, 0.0, 180.0]] },
    weighted_median_filter: -> { [texture, [color, 2, 25.5, XImgProc::WMF_EXP]] },
    ni_black_threshold: -> { [texture, [255, THRESH_BINARY, 9, 0.2, XImgProc::BINARIZATION_SAUVOLA, 128.0]] },
    thinning: -> { [lines, [XImgProc::THINNING_GUOHALL]] },
    anisotropic_diffusion: -> { [color, [0.1, 10.0, 3]] },
    qdft: -> { [color.create_quaternion_image, [0, true]] },
    qmultiply: -> { [color.create_quaternion_image, [color.create_quaternion_image]] },
    color_match_template: -> { [color, [color.crop(10, 10, 16, 16)]] },
    compute_mse: -> { [texture.add(0, nil, CV_16SC1), [texture.add(0, nil, CV_16SC1), [0, 0, 80, 60]]] },
    compute_bad_pixel_percent: lambda {
      [texture.add(0, nil, CV_16SC1), [texture.add(0, nil, CV_16SC1), [0, 0, 80, 60], 24]]
    },
    filter: lambda {
      disparity = texture.add(0, nil, CV_16SC1)
      [[XImgProc::DTFilter.new(color, 5, 5), [color]], [XImgProc::GuidedFilter.new(color, 3, 10), [color]],
       [XImgProc::AdaptiveManifoldFilter.new, [color, color]],
       [XImgProc.create_disparity_wls_filter_generic(false), [disparity, color]],
       [XImgProc::DisparityWLSFilter.new(StereoBM.new(16, 5)), [disparity, color, disparity.multiply(-1)]],
       [XImgProc::FastGlobalSmootherFilter.new(color, 100, 5), [color]]].sample
    },
    hough_point_to_line: -> { [XImgProc, [[10, 10], texture]] },
    detect_edges: -> { [XImgProc::EdgeDrawing.new, [lines]] },
    draw_segments: -> { [XImgProc::FastLineDetector.new, [color, XImgProc::FastLineDetector.new.detect(lines)]] },
    estimate_transformation: lambda {
      next [XImgProc::ContourFitting.new(64, 16), [outline, outline(24)]] if rand(2).zero?

      kind = [AffineTransformer.new(true), ThinPlateSplineShapeTransformer.new].sample
      [kind, [shape_points, shape_points, identity_matches]]
    },
    iterate: lambda {
      [[superpixels.sample, [3]], [XImgProc::ScanSegment.new(80, 60, 20), [color]],
       [XImgProc::SuperpixelSEEDS.new(80, 60, 3, 20, 3), [color, 2]]].sample
    },
    enforce_label_connectivity: -> { [superpixels.sample.tap { |s| s.iterate(2) }, [20]] },
    get_label_contour_mask: -> { [superpixels.sample.tap { |s| s.iterate(2) }, [true]] },
    process_image: -> { [XImgProc::Segmentation::GraphSegmentation.new(0.5, 100, 20), [color]] },
    process: lambda {
      search = XImgProc::Segmentation::SelectiveSearchSegmentation.new
      search.base_image = color
      [search.tap(&:switch_to_single_strategy), []]
    },
    interpolate: lambda {
      points = floats((0...140).map { |i| [[(i % 14 * 5) + 5, (i / 14 * 5) + 5]] }, CV_32FC2)
      [flow_filters.sample, [color, points, color, points]]
    }
  }.freeze

  PICTURES = {
    dct_denoising: -> { [color, [10.0, 8]] },
    oil_painting: -> { [color, [3, 1]] },
    apply_channel_gains: -> { [color, [1.0, 1.1, 0.9]] },
    balance_white: -> { [[XPhoto::SimpleWB, XPhoto::GrayworldWB, XPhoto::LearningBasedWB].sample.new, [color]] },
    extract_simple_features: -> { [XPhoto::LearningBasedWB.new, [color]] },
    intensity_transform_gamma_correction: -> { [texture, [0.5]] },
    contrast_stretching: -> { [texture, [50, 20, 200, 230]] },
    block_mean_hash: -> { [color, [1]] },
    ft02d_components: -> { [texture.add(0, nil, CV_32FC1), [kernel]] },
    ft02d_inverse_ft: lambda {
      [texture.add(0, nil, CV_32FC1).ft02d_components(kernel), [kernel, 80, 60]]
    },
    ft02d_process: -> { [texture.add(0, nil, CV_32FC1), [kernel]] },
    ft02d_iteration: -> { [texture.add(0, nil, CV_32FC1), [kernel, Mat.new(60, 80).add(1), true]] },
    ft02d_fl_process: -> { [color, [2]] },
    ft02d_fl_process_float: -> { [color, [2]] },
    ft12d_components: -> { [texture.add(0, nil, CV_32FC1), [kernel]] },
    ft12d_polynomial: -> { [texture.add(0, nil, CV_32FC1), [kernel]] },
    ft12d_process: -> { [texture.add(0, nil, CV_32FC1), [kernel]] },
    ft_inpaint: lambda {
      mask = Mat.new(60, 80).add(255).rectangle([20, 20], [24, 24], 0, FILLED)
      [texture, [mask, 2, FT::LINEAR, [FT::ONE_STEP, FT::MULTI_STEP, FT::ITERATIVE].sample]]
    },
    ft_filter: -> { [texture, [kernel]] },
    compute_saliency: lambda {
      motion = Saliency::MotionSaliencyBinWangApr2014.new.tap do |m|
        m.set_image_size(80, 60)
        m.init
      end
      [[[Saliency::StaticSaliencySpectralResidual, Saliency::StaticSaliencyFineGrained].sample.new, [color]],
       [motion, [texture]]].sample
    },
    compute_binary_map: lambda {
      saliency = Saliency::StaticSaliencySpectralResidual.new
      [saliency, [saliency.compute_saliency(color)]]
    },
    compute: lambda {
      kinds = [Quality::QualityMSE, Quality::QualityPSNR, Quality::QualitySSIM, Quality::QualityGMSD]
      [[[ImgHash::AverageHash, ImgHash::PHash, ImgHash::BlockMeanHash, ImgHash::ColorMomentHash].sample.new, [color]],
       [kinds.sample, [color, color.add(3)]], [extractors.sample, [texture, key_points]],
       [LineDescriptor::BinaryDescriptor.new, [lines, key_lines, rand(2).zero?]],
       [Face::BIF.new, [texture(64, 64).add(0, nil, CV_32FC1)]],
       [HOGDescriptor.new, [texture(64, 128), [8, 8], [0, 0]]],
       [Rapid::Rapid.new(cube, triangles), [cube_image, 40, 10, camera, *pose]]].sample
    },
    compute_features: -> { [Quality::QualityBRISQUE, [color]] },
    run: lambda {
      [[Bioinspired::Retina.new([80, 60]), [color]],
       [Bioinspired::TransientAreasSegmentationModule.new([80, 60]), [texture.add(0, nil, CV_32FC1), 0]]].sample
    },
    apply_fast_tone_mapping: lambda {
      [Bioinspired::Retina.new([80, 60]), [color]]
    },
    resample_signal: -> { [random(1, 200), [8000, 16_000]] }
  }.freeze

  FEATURES = {
    detect: lambda {
      [[detectors.sample.new, [texture]], [LineDescriptor::BinaryDescriptor.new, [lines]],
       [LineDescriptor::LSDDetector.new, [lines, 2, 1]], [XImgProc::FastLineDetector.new, [lines]],
       [HOGDescriptor.new, [texture(80, 140), 0.0, [8, 8], [0, 0]]]].sample
    },
    detect_and_compute: -> { [[XFeatures2D::AKAZE, XFeatures2D::KAZE, XFeatures2D::BRISK].sample.new, [texture, nil]] },
    detect_multi_scale: lambda {
      [HOGDescriptor.new.tap { |h| h.svm_detector = HOGDescriptor.default_people_detector }, [texture(80, 140)]]
    },
    compute_gradient: -> { [HOGDescriptor.new, [texture(64, 128), nil, nil]] },
    match: lambda {
      next [linemod, [[linemod_image], 50.0]] if rand(2).zero?

      [LineDescriptor::BinaryDescriptorMatcher.new, [line_descriptors, line_descriptors]]
    },
    knn_match: -> { [LineDescriptor::BinaryDescriptorMatcher.new, [line_descriptors, line_descriptors, 2]] },
    draw_line_matches: lambda {
      [Mat, [color, key_lines, color, key_lines, [DMatch.new(0, 0, 0, 1)]]]
    },
    draw_keylines: -> { [color, [key_lines, [255, 0, 0]]] },
    match_gms: lambda {
      points = key_points
      [XFeatures2D, [[80, 60], [80, 60], points, points, [DMatch.new(0, 0, 0, 1)], true, true, 6.0]]
    },
    match_logos: lambda {
      many = Array.new(12) { |i| KeyPoint.new(pt: [i * 5, i * i], size: 7, angle: 30) }
      [XFeatures2D, [many, many, [*0...12], [*0...12]]]
    },
    compute_signature: -> { [XFeatures2D::PCTSignatures.new(50, 10), [color]] },
    draw_signature: -> { [XFeatures2D::PCTSignatures, [color, signature, 0.1, 1]] },
    compute_quadratic_form_distance: -> { [XFeatures2D::PCTSignaturesSQFD.new, [signature, signature]] },
    compute_quadratic_form_distances: -> { [XFeatures2D::PCTSignaturesSQFD.new, [signature, [signature] * 2]] },
    cluster: lambda {
      [XFeatures2D::BOWKMeansTrainer.new(3), [random(20, 4)]]
    },
    add_template: -> { [Linemod.default_line, [[linemod_image], "a", linemod_mask]] },
    get_templates: -> { [linemod, ["a", 0]] },
    linemod_draw_features: -> { [linemod_image, [linemod.get_templates("a", 0), [0, 0], 5]] },
    compute_distance: -> { [HausdorffDistanceExtractor.new, [shape_points, shape_points]] },
    build_cost_matrix: -> { [ChiHistogramCostExtractor.new, [random(5, 6), random(5, 6)]] },
    warp_image: lambda {
      kind = [AffineTransformer.new(true), ThinPlateSplineShapeTransformer.new].sample
      [kind.tap { |t| t.estimate_transformation(shape_points, shape_points, identity_matches) }, [texture]]
    },
    apply_transformation: lambda {
      kind = [AffineTransformer.new(true), ThinPlateSplineShapeTransformer.new].sample
      [kind.tap { |t| t.estimate_transformation(shape_points, shape_points, identity_matches) }, [shape_points]]
    },
    compute_nm_channels: -> { [color, [Text::ERFILTER_NM_IHSGrad]] }
  }.freeze

  MOTION = {
    calc_optical_flow_sf: -> { [color, [color, 2, 2, 3]] },
    calc_optical_flow_sparse_to_dense: -> { [color, [color, 8, 16, 0.05, true, 500.0, 1.5]] },
    calc_optical_flow_dense_rlof: -> { [color, [color, nil, 1.0, [3, 3]]] },
    calc_optical_flow_sparse_rlof: -> { [color, [color, views.first, nil]] },
    update_motion_history: -> { [random(20, 20), [texture(20, 20), 1.0, 0.5]] },
    calc_motion_gradient: -> { [random(20, 20), [0.1, 0.5, 3]] },
    calc_global_orientation: -> { [random(20, 20), [random(20, 20), texture(20, 20), 1.0, 0.5]] },
    segment_motion: -> { [random(20, 20), [1.0, 0.5]] },
    calc: lambda {
      kinds = [Optflow::DualTVL1OpticalFlow.new(nscales: 2, warps: 1),
               Optflow::DenseRLOFOpticalFlow.new(grid_step: [3, 3]), Optflow.create_opt_flow_deep_flow,
               Optflow.create_opt_flow_pca_flow, Optflow.create_opt_flow_simple_flow]
      gray = [0, 2].include?(kinds.index(flow = kinds.sample))
      [flow, [gray ? texture : color, gray ? texture(seed: 2) : color, nil]]
    },
    init: -> { [[TrackerKCF, TrackerCSRT].sample.new, [color, [20, 20, 20, 20]]] },
    update: -> { [[TrackerKCF, TrackerCSRT].sample.new.tap { |t| t.init(color, [20, 20, 20, 20]) }, [color]] },
    apply: lambda {
      kinds = [BgSegm::BackgroundSubtractorMOG, BgSegm::BackgroundSubtractorGMG, BgSegm::BackgroundSubtractorCNT,
               BgSegm::BackgroundSubtractorGSOC, BgSegm::BackgroundSubtractorLSBP]
      [kinds.sample.new.tap { |b| b.apply(color) }, [color, 0.1]]
    },
    calculate: lambda {
      kinds = [Reg::MapperGradShift, Reg::MapperGradEuclid, Reg::MapperGradSimilar, Reg::MapperGradAffine,
               Reg::MapperGradProj]
      image = texture.add(0, nil, CV_64FC1)
      [kinds.sample.new, [image, image]]
    },
    inverse_warp: lambda {
      maps = [Reg::MapShift.new(vector(1, 2)), Reg::MapAffine.new(identity(2), vector(1, 2)), Reg::MapProjec.new(identity(3))]
      [maps.sample, [texture.add(0, nil, CV_64FC1)]]
    }
  }.freeze

  SPACE = {
    omnidir_project_points: lambda {
      [grid, [vector(0.1, 0.2, 0), vector(-2, -1.5, 8), camera, 1.0, distortion]]
    },
    omnidir_undistort_points: -> { [views.first, [camera, distortion, vector(1.0), identity(3)]] },
    omnidir_init_undistort_rectify_map: lambda {
      [camera, [distortion, vector(1.0), identity(3), camera, [80, 60], CV_32FC1, Omnidir::RECTIFY_PERSPECTIVE]]
    },
    omnidir_undistort_image: lambda {
      [color, [camera, distortion, vector(1.0), Omnidir::RECTIFY_PERSPECTIVE, camera, [80, 60]]]
    },
    omnidir_stereo_rectify: -> { [Mat, [identity(3), vector(1, 0, 0)]] },
    omnidir_stereo_reconstruct: lambda {
      [Mat, [color, color, *omnidir.values_at(0, 2, 1), *omnidir.values_at(0, 2, 1), identity(3), vector(-1, 0, 0),
             Omnidir::RECTIFY_PERSPECTIVE, 16, 5, [80, 60], camera]]
    },
    omnidir_calibrate: lambda {
      points = grid.add(0, nil, CV_64FC3)
      seen = omnidir_views
      [RbCV, [[points] * 3, seen, [80, 60], nil, nil, nil, 0, [3, 10, 0.1]]]
    },
    omnidir_stereo_calibrate: lambda {
      points = grid.add(0, nil, CV_64FC3)
      seen = omnidir_views
      [RbCV, [[points] * 3, seen, seen.map(&:dup), [80, 60], [80, 60], nil, nil, nil, nil, nil, nil, 0, [3, 10, 0.1]]]
    },
    draw_wireframe: lambda {
      [color, [cube.project_points(*pose, camera, distortion).first, triangles, [255, 0, 0], LINE_8, true]]
    },
    extract_control_points: -> { [Rapid, [40, 10, cube, *pose, camera, [80, 60], triangles]] },
    extract_line_bundle: lambda {
      points = Rapid.extract_control_points(40, 10, cube, *pose, camera, [80, 60], triangles).first
      [Rapid, [10, points, cube_image]]
    },
    find_correspondencies: lambda {
      points = Rapid.extract_control_points(40, 10, cube, *pose, camera, [80, 60], triangles).first
      [Rapid.extract_line_bundle(10, points, cube_image).first, []]
    },
    rapid: -> { [cube_image, [40, 10, cube, triangles, camera, *pose]] },
    decode: lambda {
      pattern = gray_code
      images = pattern.generate.map { |i| i.resize([32, 16], interpolation: INTER_NEAREST) }
      black = [Mat.new(16, 32)] * 2
      [pattern, [[images, images], black, black.map { |b| b.add(255) }, StructuredLight::DECODE_3D_UNDERWORLD]]
    },
    get_proj_pixel: -> { [gray_code, [gray_code.generate, 3, 4]] },
    compute_phase_map: -> { [wave(120), [wave(120).generate]] },
    compute_data_modulation_term: -> { [wave, [wave.generate, Mat.new(60, 60).add(255)]] },
    unwrap_phase_map: lambda {
      phases = random(60, 60, CV_32FC1, -3, 3)
      next [wave, [phases, [60, 60]]] if rand(2).zero?

      settings = PhaseUnwrapping::HistogramPhaseUnwrapping::Params.new(width: 60, height: 60)
      [PhaseUnwrapping::HistogramPhaseUnwrapping.new(settings), [phases, Mat.new(60, 60).add(255)]]
    },
    find_pro_cam_matches: -> { [wave, [random(60, 60), random(60, 60)]] },
    render: -> { [Plot::Plot2d.new(random(1, 20, CV_64FC1)), []] },
    process: lambda {
      [Stereo::QuasiDenseStereo.new([80, 60]), [texture, texture(seed: 1)]]
    }
  }.freeze

  # A dome with a bump, and its normals. No turn maps it onto itself.
  def surface(count = 24)
    points = (-count..count).step(2).to_a.product((-count..count).step(2).to_a).map do |a, b|
      x, y = [a, b].map { |v| v * 1.2 / count }
      [x, y * 1.5, Math.cos(x) + (y * 0.3) + Math.exp(-8 * (((x - 0.5)**2) + ((y - 0.3)**2)))]
    end
    floats(points).compute_normals_pc3d(8, true, [0, 0, 10])
  end

  def turn = floats([[0.98, -0.199, 0, 0.1], [0.199, 0.98, 0, 0.05], [0, 0, 1, 0.02], [0, 0, 0, 1]], CV_64FC1)

  def moving(step = 0) = texture(120, 100, seed: 3, detail: 6).cvt_color(COLOR_GRAY2BGR).then { |i| shift(i, step) }

  def shift(image, step)
    image.warp_affine(floats([[1, 0, step], [0, 1, step]]), [120, 100], border_mode: BORDER_REFLECT)
  end

  def legacy_trackers
    [Legacy::TrackerMIL, Legacy::TrackerBoosting, Legacy::TrackerMedianFlow, Legacy::TrackerTLD, Legacy::TrackerKCF,
     Legacy::TrackerMOSSE, Legacy::TrackerCSRT]
  end

  TARGET = [40, 30, 32, 28].freeze

  # The smallest forest that StructuredEdgeDetection reads: one decision in each of two trees.
  EDGE_MODEL = <<~YAML
    %YAML:1.0
    options: { stride: 2, shrinkNumber: 2, patchSize: 16, patchInnerSize: 8, numberOfGradientOrientations: 4,
       gradientSmoothingRadius: 0, regFeatureSmoothingRadius: 2, ssFeatureSmoothingRadius: 8,
       gradientNormalizationRadius: 4, selfsimilarityGridSize: 5, numberOfTrees: 2, numberOfTreesToEvaluate: 1 }
    childs: [ [ 2, 0, 0 ], [ 2, 0, 0 ] ]
    featureIds: [ [ 227, 0, 0 ], [ 227, 0, 0 ] ]
    thresholds: [ [ 0.1, 0., 0. ], [ 0.1, 0., 0. ] ]
    edgeBoundaries: [ [ 0, 0, 0, 4 ], [ 4, 4, 8 ] ]
    edgeBins: [ [ 27, 28, 35, 36 ], [ 27, 28, 35, 36 ] ]
  YAML

  def edge_detector
    Dir.mktmpdir do |dir|
      path = File.join(dir, "edges.yml")
      File.write(path, EDGE_MODEL)
      XImgProc::StructuredEdgeDetection.new(path)
    end
  end

  def edges = edge_detector.detect_edges(color.multiply([1 / 255.0] * 3, 1, CV_32FC3))

  def text
    Mat.new(120, 300, CV_8UC3).add([255, 255, 255])
       .put_text("Hello", [20, 80], FONT_HERSHEY_SIMPLEX, 3, [0, 0, 0], thickness: 9)
  end

  OBJECTS = {
    init: -> { [legacy_trackers.sample.new, [moving, TARGET]] },
    update: lambda {
      next [Legacy::MultiTracker.new.add(Legacy::TrackerMOSSE.new, moving, TARGET), [moving(1)]] if rand(5).zero?

      [legacy_trackers.sample.new.init(moving, TARGET), [moving(1)]]
    },
    add: -> { [Legacy::MultiTracker.new, [legacy_trackers.sample.new, moving, TARGET]] },
    upgrade_tracking_api: -> { [Legacy, [legacy_trackers.sample.new]] },
    compute_normals_pc3d: -> { [surface(8), [6, false, [0, 0, 0]]] },
    sample_pc_by_quantization: -> { [surface, [[-2, 2], [-2, 2], [-2, 4], 0.1, true]] },
    transform_pc_pose: -> { [surface, [turn]] },
    add_noise_pc: -> { [surface, [0.1]] },
    train_model: -> { [PPFMatch3D::PPF3DDetector.new(0.1), [surface]] },
    match: lambda {
      [PPFMatch3D::PPF3DDetector.new(0.1).train_model(surface), [surface.transform_pc_pose(turn), 0.2, 0.1]]
    },
    register_model_to_scene: lambda {
      poses = rand(2).zero? ? [] : [[PPFMatch3D::Pose3D.new.update_pose(turn)]]
      [PPFMatch3D::ICP.new(20, 0.05, 2.5, 3), [surface, surface.transform_pc_pose(turn), *poses]]
    },
    update_pose: -> { [PPFMatch3D::Pose3D.new, [turn]] },
    update_pose_quat: -> { [PPFMatch3D::Pose3D.new, [[1, 0, 0, 0], [1, 2, 3]]] },
    append_pose: -> { [PPFMatch3D::Pose3D.new.update_pose(turn), [turn]] },
    perform_segment_cpu: -> { [HFS::HfsSegment.new(60, 80), [color, false]] },
    xphoto_inpaint: lambda {
      mask = Mat.new(60, 80).add(255).rectangle([20, 20], [30, 26], 0, FILLED)
      [color, [mask, [XPhoto::INPAINT_SHIFTMAP, XPhoto::INPAINT_FSR_FAST].sample]]
    },
    detect_text_swt: -> { [text, [true]] },
    get_features: -> { [XImgProc::RFFeatureGetter.new, [random(60, 80, CV_32FC3), 4, 0, 2, 13, 4]] },
    detect_edges: -> { [edge_detector, [random(60, 80, CV_32FC3)]] },
    compute_orientation: -> { [edge_detector, [random(60, 80)]] },
    edges_nms: -> { [edge_detector, [random(60, 80), random(60, 80, CV_32FC1, 0, 3), 2, 5, 1.1, false]] },
    get_bounding_boxes: lambda {
      boxes = XImgProc::EdgeBoxes.new
      boxes.min_box_area = 100
      [boxes, [edges, edge_detector.compute_orientation(edges)]]
    },
    compute: lambda {
      next [[ImgHash::MarrHildrethHash, ImgHash::RadialVarianceHash].sample.new, [color]] if rand(2).zero?

      kind = [XFeatures2D::VGG, XFeatures2D::BoostDesc].sample
      [kind.new(kind.constants(false).grep(/\A(VGG|BGM|LBGM|BIN)/).map { |name| kind.const_get(name) }.sample),
       [texture(160, 120), ORB.new(20).detect(texture(160, 120))]]
    }
  }.freeze

  CONTRIB_CALLS = [LEARNING, FILTERS, PICTURES, FEATURES, MOTION, SPACE, OBJECTS, NONFREE ? NONFREE_CALLS : {}]
                  .flat_map(&:to_a).freeze
end
