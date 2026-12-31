# frozen_string_literal: true

require "mkmf-rice"

cflags = pkg_config("opencv5", "cflags") or abort <<~MSG
  OpenCV 5 was not found by pkg-config. Install it first:
    macOS: brew install opencv
    Linux: build it from source, see https://github.com/DoiYu1025/rbcv#installation
  If it is installed, add the directory of opencv5.pc to PKG_CONFIG_PATH.
MSG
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
modules.each { |lib| $libs = append_library($libs, "opencv_#{lib}") }

# Makes all symbols private by default to avoid unintended conflict with other gems.
$CXXFLAGS << " -fvisibility=hidden"

create_makefile("rbcv/rbcv")
