# frozen_string_literal: true
# RailForge Pro -- plugin entry point.
#
# SketchUp loads this file when the plugin is installed (via Extension
# Manager or an .rbz). It loads the engine modules and registers the
# menu + toolbar.

require 'sketchup.rb'

module RailForge
  PLUGIN_ROOT = File.dirname(__FILE__).freeze
  NAME = 'RailForge Pro'.freeze
  VERSION = '2.0.0'.freeze
  WEBSITE = 'https://github.com/learnerarchitecture-debug/Railforge-pro'.freeze

  def self.load!
    %w[
      railforge/core/common.rb
      railforge/core/polyline.rb
      railforge/core/planner.rb
      railforge/core/units.rb
      railforge/core/vault.rb
      railforge/core/memstore.rb
      railforge/core/license.rb
      railforge/plugin/hardware.rb
      railforge/plugin/updater.rb
      railforge/plugin/app.rb
    ].each do |rel|
      Sketchup.require(File.join(PLUGIN_ROOT, rel))
    end

    Plugin.setup!
  end
end

unless file_loaded?('railforge.rb')
  file_loaded('railforge.rb')
  RailForge.load!
end
