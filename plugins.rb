require "bundler"
require "bundler/why"

module Bundler
  module Why
    class Plugin < ::Bundler::Plugin::API
      command "why"
      command "tree"

      def exec(command_name, args)
        case command_name
        when "tree" then ::Bundler::Why::Tree.start(args)
        else ::Bundler::Why::CLI.start(args)
        end
      end
    end
  end
end
