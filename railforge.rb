# frozen_string_literal: true
# RailForge Pro -- extension registrar.
#
# SketchUp loads this file at startup. It registers a SketchupExtension so
# the plugin appears in Extension Manager, can be enabled/disabled, and is
# removed cleanly when uninstalled. The heavy lifting lives in
# railforge/main.rb, which SketchUp loads through the extension object.
#
# Keep the version here as the single source of truth for the plugin.

require 'sketchup.rb'
require 'extensions.rb'

module RailForge
  PLUGIN_ROOT = File.dirname(__FILE__).freeze
  NAME = 'RailForge Pro'.freeze
  VERSION = '2.0.1'.freeze
  WEBSITE = 'https://github.com/learnerarchitecture-debug/Railforge-pro'.freeze
  CREATOR = 'Archinsights Studios'.freeze
  COPYRIGHT = '© 2026 Archinsights Studios. All rights reserved.'.freeze
  DESCRIPTION = 'Generate welded architectural railings along any selected path, ' \
                'with exact imperial/metric units, presets, encrypted memory, and updates.'.freeze

  unless defined?(@extension_registered) && @extension_registered
    extension = SketchupExtension.new(NAME, File.join(PLUGIN_ROOT, 'railforge', 'main.rb'))
    extension.version = VERSION
    extension.creator = CREATOR
    extension.copyright = COPYRIGHT
    extension.description = DESCRIPTION
    Sketchup.register_extension(extension, true)
    @extension_registered = true
  end
end
