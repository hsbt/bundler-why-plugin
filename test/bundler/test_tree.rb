# frozen_string_literal: true

require "test_helper"

class Bundler::TestTree < Minitest::Test
  LOCKFILE = <<~L
    GEM
      remote: https://rubygems.org/
      specs:
        actionpack (8.0.1)
          activesupport (= 8.0.1)
          rack (>= 2.2.4, < 4)
        activesupport (8.0.1)
        rack (3.1.0)
        rails (8.0.1)
          actionpack (= 8.0.1)
          activesupport (= 8.0.1)
          bundler (>= 1.15.0)
        sidekiq (7.3.0)
          rack (>= 2.2.4)

    PLATFORMS
      ruby

    DEPENDENCIES
      rails (~> 8.0)
      sidekiq
      tzinfo-data
  L

  def test_dependencies_of_the_gemfile
    assert_equal <<~O, tree
      rails (8.0.1) [~> 8.0]
      ├── actionpack (8.0.1) [= 8.0.1]
      │   ├── activesupport (8.0.1) [= 8.0.1]
      │   └── rack (3.1.0) [>= 2.2.4, < 4]
      └── activesupport (8.0.1) [= 8.0.1]
      sidekiq (7.3.0)
      └── rack (3.1.0) [>= 2.2.4]
    O
  end

  def test_dependents_of_a_gem
    assert_equal <<~O, tree("activesupport")
      activesupport (8.0.1)
      ├── actionpack (8.0.1) [= 8.0.1]
      │   └── rails (8.0.1) [= 8.0.1]
      │       └── Gemfile [~> 8.0]
      └── rails (8.0.1) [= 8.0.1] (*)

      (*) Already expanded above
    O
  end

  def test_unknown_gem
    error = assert_raises(Bundler::GemNotFound) { tree("sidekik") }

    assert_match(/\ACould not find gem 'sidekik'/, error.message)
  end

  def test_no_lockfile
    error = assert_raises(Bundler::GemfileLockNotFound) { Bundler::Why::Tree.new(nil, nil).run }

    assert_equal "Could not find Gemfile.lock. Run `bundle lock` to generate it.", error.message
  end

  def test_no_gems
    assert_equal "No gems in the Gemfile\n", tree(lockfile: "GEM\n  specs:\n\nDEPENDENCIES\n")
  end

  def test_circular_dependencies
    lockfile = <<~L
      GEM
        specs:
          chicken (1.0)
            egg
          egg (2.0)
            chicken (>= 1.0)

      DEPENDENCIES
        chicken
    L

    assert_equal <<~O, tree(lockfile: lockfile)
      chicken (1.0)
      └── egg (2.0)
          └── chicken (1.0) [>= 1.0] (*)

      (*) Already expanded above
    O
  end

  def test_platform_variants_are_one_gem
    lockfile = <<~L
      GEM
        specs:
          foo (1.0)
            only_ruby
            shared (~> 1.0)
          foo (1.0-java)
            shared
          only_ruby (1.0)
          shared (1.0)

      PLATFORMS
        java
        ruby

      DEPENDENCIES
        foo
    L

    assert_equal <<~O, tree(lockfile: lockfile)
      foo (1.0)
      ├── only_ruby (1.0)
      └── shared (1.0) [~> 1.0 or >= 0]
    O
  end

  def test_git_revision
    lockfile = <<~L
      GIT
        remote: https://example.com/foo.git
        revision: 0123456789abcdef0123456789abcdef01234567
        specs:
          foo (1.0)

      DEPENDENCIES
        foo!
    L

    assert_equal "foo (1.0 0123456)\n", tree(lockfile: lockfile)
  end

  def test_overrides
    skip "This Bundler has no overrides in the lockfile" unless Bundler::LockfileParser.method_defined?(:overrides)

    lockfile = <<~L
      GEM
        specs:
          app (1.0)
            dropped
            old (< 2)
          dropped (1.0)
          fork (3.0)

      DEPENDENCIES
        app
        dropped

      OVERRIDES
        "dropped", with: nil, in: "app"
        "old", with: "fork", in: "app"
    L

    assert_equal <<~O, tree(lockfile: lockfile)
      app (1.0)
      └── fork (3.0)
      dropped (1.0)
    O
  end

  def test_arguments
    usage = "Usage: bundle tree [GEM]"

    assert_equal "#{usage}\n", capture_io { Bundler::Why::Tree.start(["--help"]) }.first
    [["--all"], ["rack", "rails"]].each do |args|
      error = assert_raises(Bundler::InvalidOption) { Bundler::Why::Tree.start(args) }
      assert_equal usage, error.message
    end
  end

  private

  def tree(gem_name = nil, lockfile: LOCKFILE)
    locked_gems = Bundler::LockfileParser.new(lockfile)
    capture_io { Bundler::Why::Tree.new(gem_name, locked_gems).run }.first
  end
end
