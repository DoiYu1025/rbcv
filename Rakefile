# frozen_string_literal: true

require "bundler/gem_tasks"
require "minitest/test_task"

Minitest::TestTask.create

require "rubocop/rake_task"

RuboCop::RakeTask.new

require "rake/extensiontask"

task build: :compile

GEMSPEC = Gem::Specification.load("rbcv.gemspec")

Rake::ExtensionTask.new("rbcv", GEMSPEC) do |ext|
  ext.lib_dir = "lib/rbcv"
end

task default: %i[clobber compile test rubocop]
