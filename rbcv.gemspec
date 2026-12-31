# frozen_string_literal: true

require_relative "lib/rbcv/version"

Gem::Specification.new do |spec|
  spec.name = "rbcv"
  spec.version = RbCV::VERSION
  spec.authors = ["DoiYu1025"]

  spec.summary = "Lightweight OpenCV bindings for Ruby"
  spec.description = "OpenCV image processing, neural networks, detection, calibration and video with a Ruby-style API."
  spec.homepage = "https://github.com/DoiYu1025/rbcv"
  spec.license = "MIT"
  spec.required_ruby_version = ">= 3.3.0"
  spec.metadata["allowed_push_host"] = "https://rubygems.org"
  spec.metadata["homepage_uri"] = spec.homepage
  spec.metadata["source_code_uri"] = "https://github.com/DoiYu1025/rbcv"
  spec.metadata["changelog_uri"] = "https://github.com/DoiYu1025/rbcv/blob/main/CHANGELOG.md"

  # Uncomment the line below to require MFA for gem pushes.
  # This helps protect your gem from supply chain attacks by ensuring
  # no one can publish a new version without multi-factor authentication.
  # See: https://guides.rubygems.org/mfa-requirement-opt-in/
  # spec.metadata["rubygems_mfa_required"] = "true"

  # Specify which files should be added to the gem when it is released.
  # The `git ls-files -z` loads the files in the RubyGem that have been added into git.
  gemspec = File.basename(__FILE__)
  spec.files = IO.popen(%w[git ls-files -z], chdir: __dir__, err: IO::NULL) do |ls|
    ls.readlines("\x0", chomp: true).reject do |f|
      (f == gemspec) ||
        f.start_with?(*%w[bin/ .claude/ CLAUDE.md docs/ Gemfile .gitignore test/ .github/ .rubocop.yml])
    end
  end
  spec.bindir = "exe"
  spec.executables = spec.files.grep(%r{\Aexe/}) { |f| File.basename(f) }
  spec.require_paths = ["lib"]
  spec.extensions = ["ext/rbcv/extconf.rb"]

  spec.add_dependency "rice", "~> 4.12"

  # For more information and examples about making a new gem, check out our
  # guide at: https://guides.rubygems.org/make-your-own-gem/
end
