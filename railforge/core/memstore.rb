# frozen_string_literal: true
# RailForge Pro -- Memory store (persists user state, fully encrypted).
#
# Two encrypted slots live in the registry:
#   "license" : { key, email, hwid, activated }  -- the activated license
#   "mem"     : { last, presets, recents, updater, ui }
#
# +storage+ is a tiny duck interface: read(name) -> String|nil and
# write(name, String). Inside SketchUp it maps to Sketchup.read_default /
# write_default; tests use a Hash shim.

require_relative 'vault'

module RailForge
  module Core
    class MemStore
      SLOTS = %w[license mem].freeze

      attr_reader :vault

      DEFAULT_MEM = {
        'last' => {},
        'presets' => {},
        'recents' => [],
        'updater' => { 'repo' => '', 'auto' => true, 'last_check' => '' },
        'ui' => { 'tab' => 'gen' }
      }.freeze

      # +seed+ is the machine-scoped key seed (hardware ID derived).
      def initialize(storage, seed)
        @storage = storage
        @vault = Vault.new(seed)
      end

      # ---- generic slot access -------------------------------------------

      def slot(name)
        raise ArgumentError, "unknown slot #{name}" unless SLOTS.include?(name)

        blob = @storage.read(name)
        return {} if blob.to_s.empty?

        @vault.unseal(blob) || {}
      end

      def save_slot(name, data)
        raise ArgumentError, "unknown slot #{name}" unless SLOTS.include?(name)

        @storage.write(name, @vault.seal(data))
      end

      # ---- license slot ---------------------------------------------------

      def license
        slot('license')['license']
      end

      def set_license!(email, key, hwid, activated_at)
        save_slot('license', 'license' =>
          { 'email' => email.to_s, 'key' => key.to_s,
            'hwid' => hwid.to_s, 'activated' => activated_at.to_s })
        nil
      end

      def clear_license!
        save_slot('license', 'license' => nil)
        nil
      end

      # ---- memory slot ----------------------------------------------------

      def memory
        doc = slot('mem')
        doc = {} unless doc.is_a?(Hash)
        merged = doc.dup
        DEFAULT_MEM.each do |key, default|
          given = merged[key]
          merged[key] =
            if given.nil?
              default.dup
            elsif default.is_a?(Hash) && given.is_a?(Hash)
              default.merge(given)
            elsif default.is_a?(Array) && given.is_a?(Array)
              default + given
            else
              given
            end
        end
        merged
      end

      def save_memory!(doc)
        save_slot('mem', doc)
      end

      def mutate!(doc = memory)
        result = yield doc
        save_memory!(doc)
        doc
      end

      # Last used generator settings.
      def last_settings
        memory['last'] || {}
      end

      def set_last_settings!(hash)
        mutate! { |doc| doc['last'] = hash }
        hash
      end

      # Named presets store the same payload shape as last settings.
      def presets
        memory['presets'] || {}
      end

      # Returns [ok, message]
      def save_preset!(name, settings)
        key = name.to_s.strip
        return [false, 'Preset name is empty.'] if key.empty?
        return [false, 'Preset name is too long (40 characters max).'] if key.length > 40

        mutate! do |doc|
          doc['presets'] ||= {}
          doc['presets'][key] = settings
        end
        [true, key]
      end

      def delete_preset!(name)
        mutate! do |doc|
          doc['presets'] ||= {}
          doc['presets'].delete(name.to_s)
        end
        [true, nil]
      end

      # Recent component paths (most recent first, capped).
      def recents(cap = 8)
        list = memory['recents'] || []
        list.is_a?(Array) ? list.first(cap) : []
      end

      def add_recent!(path, cap = 8)
        return if path.to_s.empty?

        mutate! do |doc|
          doc['recents'] = ([(path.to_s)] + ((doc['recents'] || []).select { |p| p != path.to_s })).first(cap)
        end
        nil
      end

      def clear_recents!
        mutate! { |doc| doc['recents'] = [] }
        nil
      end

      # Updater configuration.
      def updater_config
        cfg = memory['updater']
        cfg.is_a?(Hash) ? cfg : DEFAULT_MEM['updater']
      end

      def updater_repo
        updater_config['repo'].to_s
      end

      def updater_auto?
        updater_config['auto'].to_s != 'false'
      end

      def set_updater_config!(hash)
        mutate! do |doc|
          cfg = (doc['updater'] || {}).merge(hash || {})
          doc['updater'] = cfg
        end
        updater_config
      end

      # UI preference (active tab etc.).
      def ui_pref
        (memory['ui'] || {}).dup
      end

      def set_ui_pref!(hash)
        mutate! { |doc| doc['ui'] = (doc['ui'] || {}).merge(hash || {}) }
        nil
      end
    end
  end
end
