# frozen_string_literal: true

require "bundler"
require "bundler/cli"
require "bundler/cli/common"

module Bundler
  module Why
    # Prints the dependency tree of the bundle, or the gems that depend on one
    # gem. Only the lockfile is read, so the gems do not have to be installed.
    class Tree
      USAGE = "Usage: bundle tree [GEM]"

      def self.start(args)
        return Bundler.ui.info(USAGE) if args.include?("--help") || args.include?("-h")
        raise InvalidOption, USAGE if args.size > 1 || args.first&.start_with?("-")

        new(args.first).run
      end

      def initialize(gem_name = nil, locked_gems = Bundler.locked_gems)
        @gem_name = gem_name
        @locked_gems = locked_gems
      end

      def run
        unless @locked_gems
          raise GemfileLockNotFound, "Could not find #{Bundler.default_lockfile.basename}. " \
            "Run `bundle lock` to generate it."
        end

        Bundler::CLI::Common.ensure_all_gems_in_lockfile!([@gem_name], @locked_gems) if @gem_name

        # The platform variants of a gem are shown as one gem.
        # Bundler 2.4 does not sort them by platform.
        @locked_specs = @locked_gems.specs.sort_by(&:full_name)
        @specs = @locked_specs.group_by(&:name)
        @branches = branches
        @expanded = {}
        @omitted = false

        if @gem_name
          print_gem(@gem_name)
        elsif @branches.key?(:gemfile)
          @branches[:gemfile].each {|name, requirements| print_gem(name, requirements) }
        else
          Bundler.ui.info "No gems in the Gemfile"
        end

        Bundler.ui.info "\n(*) Already expanded above" if @omitted
      end

      private

      # Maps each gem to its dependencies, or to its dependents when a gem name
      # was given, and those to the requirements between the two. The Gemfile
      # takes part as :gemfile. Dependencies without a locked spec are left out,
      # which are Bundler itself and gems for platforms that are not locked.
      def branches
        dependencies = [[:gemfile, @locked_gems.dependencies.values]]
        dependencies.concat(@locked_specs.map {|spec| [spec.name, dependencies_of(spec)] })

        dependencies.each_with_object({}) do |(parent, deps), branches|
          deps.each do |dep|
            next unless @specs.key?(dep.name)

            from, to = @gem_name ? [dep.name, parent] : [parent, dep.name]
            requirements = (branches[from] ||= {})[to] ||= []
            requirements << dep.requirement.to_s
          end
        end
      end

      # Bundler 4.1 and later can record overrides that replace a dependency.
      def dependencies_of(spec)
        return spec.dependencies unless @locked_gems.respond_to?(:overrides)

        Override.rewrite_dependencies(@locked_gems.overrides, spec.name, spec.dependencies)
      end

      def print_gem(name, requirements = [], prefix = "", indent = "")
        line = "#{prefix}#{label(name)}"
        # Platform variants can have different requirements on the same gem.
        requirement = requirements.uniq.join(" or ")
        line += " [#{requirement}]" unless ["", ">= 0"].include?(requirement)

        children = @branches.fetch(name, {}).to_a
        if children.any? && @expanded[name]
          @omitted = true
          return Bundler.ui.info "#{line} (*)"
        end

        Bundler.ui.info line
        @expanded[name] = true

        *children, last_child = children
        children.each {|child| print_gem(*child, "#{indent}├── ", "#{indent}│   ") }
        print_gem(*last_child, "#{indent}└── ", "#{indent}    ") if last_child
      end

      def label(name)
        return "Gemfile" if name == :gemfile

        spec = @specs[name].first
        "#{name} (#{spec.version}#{spec.git_version})"
      end
    end
  end
end
