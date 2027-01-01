# frozen_string_literal: true

require "mkmf-rice"

cflags = pkg_config("opencv5", "cflags") or abort <<~MSG
  OpenCV 5 was not found by pkg-config. Install it first:
    macOS: brew install opencv
    Linux: build it from source, see https://github.com/DoiYu1025/rbcv#installation
  If it is installed, add the directory of opencv5.pc to PKG_CONFIG_PATH.
MSG
version = pkg_config("opencv5", "modversion").to_s
if Gem::Version.new(version) < Gem::Version.new("5.1")
  abort "RbCV needs OpenCV 5.1 or later, but pkg-config found #{version}. Update it, or set PKG_CONFIG_PATH."
end
modules = %w[
  core flann geometry imgproc features imgcodecs videoio video photo stereo calib objdetect dnn ptcloud
  stitching highgui
]
incdirs = cflags.scan(/-I(\S+)/).flatten
missing = modules.reject { |mod| incdirs.any? { |dir| File.exist?("#{dir}/opencv2/#{mod}.hpp") } }
unless missing.empty?
  abort "OpenCV 5 was built without: #{missing.join(", ")}. Rebuild it with bin/build-opencv from the rbcv repository."
end
$INCFLAGS << " " << cflags
# opencv5.pc lists every module; link only what is used.
libdirs = pkg_config("opencv5", "libs-only-L").to_s.scan(/-L(\S+)/).flatten
# rpath lets Ruby find an OpenCV installed outside the system library path.
libdirs.each { |dir| $LDFLAGS << " -L#{dir} -Wl,-rpath,#{dir}" }
# Modules of opencv_contrib are optional: generated_contrib.cpp skips those that are not here. --without-contrib
# leaves out all of them.
available = with_config("contrib", true) ? pkg_config("opencv5", "libs-only-l").to_s.scan(/-lopencv_(\S+)/).flatten : []
contrib = %w[
  ml bgsegm bioinspired ccalib dnn_superres face fuzzy hfs img_hash intensity_transform line_descriptor optflow
  phase_unwrapping plot quality rapid reg rgbd saliency shape signal structured_light surface_matching text
  tracking wechat_qrcode xfeatures2d ximgproc xobjdetect xphoto xstereo
].select { |mod| available.include?(mod) && incdirs.any? { |dir| Dir["#{dir}/opencv2/#{mod}{,.hpp}"].any? } }
contrib.each { |mod| $defs << "-DRBCV_#{mod.upcase}" }
puts "modules of opencv_contrib: #{contrib.empty? ? "none" : contrib.join(", ")}"
(modules + contrib).each { |lib| $libs = append_library($libs, "opencv_#{lib}") }

# Makes all symbols private by default to avoid unintended conflict with other gems.
$CXXFLAGS << " -fvisibility=hidden"

create_makefile("rbcv/rbcv")
