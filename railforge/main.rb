# frozen_string_literal: true
# RailForge Pro -- extension entry point loaded by SketchupExtension.
#
# The registrar in railforge.rb defines the plugin identity and registers
# the extension. This file loads the engine and builds the menu/toolbar.

require 'sketchup.rb'

module RailForge
  # Build channel manifest, written by tools/build_rbz.ps1 into every
  # package. It lives inside the archive, so installing one edition over the
  # other always updates the channel too (no stale marker files).
  # The Extension Warehouse forbids third-party self-updaters, so that
  # package ships without updater.rb and with "warehouse" in the manifest.
  EDITION =
    begin
      File.read(File.join(PLUGIN_ROOT, 'railforge', 'edition')).strip.downcase
    rescue StandardError
      'direct'
    end.freeze
  WAREHOUSE = (EDITION == 'warehouse').freeze

  def self.load!
    return if @loaded

    files = %w[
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
    ]
    files.delete('railforge/plugin/updater.rb') if WAREHOUSE

    files.each do |rel|
      Sketchup.require(File.join(PLUGIN_ROOT, rel))
    end

    Plugin.setup!
    @loaded = true
  end
end

RailForge.load!
