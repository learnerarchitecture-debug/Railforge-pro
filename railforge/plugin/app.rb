# frozen_string_literal: true
# RailForge Pro -- SketchUp application layer.
#
# Contains the HtmlDialog controller, all UI callbacks, the generation
# engine, the component-preparation tool and plugin registration.
# SketchUp-only APIs live here; the pure logic lives in railforge/core.

require 'json'
require 'tmpdir'
require 'date'

require_relative '../core/common'
require_relative '../core/polyline'
require_relative '../core/planner'
require_relative '../core/units'
require_relative '../core/vault'
require_relative '../core/memstore'
require_relative '../core/license'
require_relative 'hardware'
require_relative 'updater' unless defined?(RailForge::WAREHOUSE) && RailForge::WAREHOUSE

module RailForge
  module Plugin
    # Shorthand for the pure-vector helpers (RailForge::Core::V3).
    V3 = Core::V3

    REG_NS = 'archinsights.railforge'
    LEGACY_NS = 'com.archinsights.railingsuite'
    DEFAULT_API_URL = 'https://api.archinsights.com/railing-suite/activate'

    # Persistent registry backing for the encrypted MemStore.
    class RegistryStore
      def read(name)
        Sketchup.read_default(REG_NS, name, nil)
      rescue StandardError
        nil
      end

      def write(name, value)
        Sketchup.write_default(REG_NS, name, value)
      rescue StandardError
        nil
      end
    end

    class Controller
      attr_reader :dialog, :mem, :updater

      # ---- lifecycle --------------------------------------------------

      def initialize
        @dialog = nil
        @updater = defined?(RailForge::Plugin::Updater) ? RailForge::Plugin::Updater.new : nil
        dir =
          begin
            Sketchup.temp_dir
          rescue StandardError
            Dir.tmpdir rescue Dir.home
          end
        @log_path = File.join(dir.to_s, 'railforge_debug_log.txt')
        @mem = RailForge::Core::MemStore.new(RegistryStore.new, RailForge::Plugin::Hardware.vault_seed)
      end

      def self.instance
        @instance ||= new
      end

      def show_dialog
        @dialog = nil unless @dialog && @dialog.valid?
        unless @dialog
          @dialog = UI::HtmlDialog.new(
            dialog_title: "#{RailForge::NAME} (v#{RailForge::VERSION})",
            preferences_key: REG_NS,
            scrollable: false,
            resizable: true,
            width: 480,
            height: 780,
            style: UI::HtmlDialog::STYLE_DIALOG
          )
          @dialog.set_file(File.join(RailForge::PLUGIN_ROOT, 'railforge', 'ui', 'index.html'))
          attach_callbacks
        end
        @dialog.show
        @dialog
      end

      # ---- callback registration ----------------------------------------

      def attach_callbacks
        @dialog.add_action_callback('ready') { |_| on_ready }
        @dialog.add_action_callback('browse_component') { |_| on_browse_component }
        @dialog.add_action_callback('comp_info') { |_, path| on_comp_info(path) }
        @dialog.add_action_callback('detect_selection') { |_| on_detect_selection }
        @dialog.add_action_callback('generate_railing') { |_, data| generate(data) }
        @dialog.add_action_callback('prepare_component') { |_| prepare_active_model }
        @dialog.add_action_callback('ui_tab') { |_, tab| @mem.set_ui_pref!('tab' => tab.to_s) }
        @dialog.add_action_callback('set_ui') { |_, hash| on_set_ui(hash) }

        # memory / presets
        @dialog.add_action_callback('save_preset') { |_, name, data_json| on_save_preset(name.to_s, data_json) }
        @dialog.add_action_callback('delete_preset') { |_, name| on_delete_preset(name) }
        @dialog.add_action_callback('clear_recents') { |_| on_clear_recents }

        # licensing
        @dialog.add_action_callback('on_activation_success') do |_, email, key, _type, _expires|
          on_activation_success(email, key)
        end
        @dialog.add_action_callback('on_activation_offline_fallback') { |_, email, key| on_activation_offline(email, key) }
        @dialog.add_action_callback('deactivate_license') { |_| deactivate_license }

        # updater (omitted from the Extension Warehouse build)
        if @updater
          @dialog.add_action_callback('save_updater_config') { |_, repo, auto| on_save_updater_config(repo, auto) }
          @dialog.add_action_callback('updater_start') { |_, repo, auto_dl| on_updater_start(repo, auto_dl) }
          @dialog.add_action_callback('updater_install') { |_| updater_install }
          @dialog.add_action_callback('updater_poll') do |_|
            snap = @updater.snapshot
            push_js('setUpdaterState', snap)
            snap
          end
          @dialog.add_action_callback('open_release_page') { |_, url| open_release_page(url) }
        end

        @dialog.add_action_callback('open_log') { |_| open_log }
      end

      def push_js(fn, payload = nil)
        return unless @dialog && @dialog.valid?

        call = payload.nil? ? "#{fn}()" : "#{fn}(#{JSON.generate(payload)})"
        @dialog.execute_script(call)
      rescue StandardError
        nil
      end

      # Lightweight progress push to the dialog (guarded, cheap).
      def progress(pct, msg)
        push_js('rfProgress', { 'pct' => pct.to_i, 'msg' => msg.to_s })
      end

      # ---- ready / state ------------------------------------------------

      def on_ready
        log_line('UI ready.')
        migrate_legacy_license

        push_js('setVersion', { 'name' => RailForge::NAME, 'version' => RailForge::VERSION })
        push_js('setEdition', { 'warehouse' => RailForge::WAREHOUSE })
        push_js('setHardwareId', RailForge::Plugin::Hardware.id)

        api_url = Sketchup.read_default(REG_NS, 'activation_url', DEFAULT_API_URL)
        push_js('setActivationUrl', api_url.to_s)

        resolved = resolve_model_unit
        push_js('setAutoUnits', resolved)

        push_js('setMemoryState', memory_state_payload)
        send_license_status
      end

      # Resolves what "auto" means on this model. LengthFormat is the
      # display format; LengthUnit is only trustworthy in Decimal format.
      def resolve_model_unit
        unit_sym = 'mm'
        begin
          opts = Sketchup.active_model.options['UnitsOptions']
          format = opts['LengthFormat']
          length_unit = opts['LengthUnit']
          unit_sym = RailForge::Core::Units.model_unit(format, length_unit)
        rescue StandardError
          unit_sym = 'mm'
        end
        { 'unit' => 'auto', 'resolved' => unit_sym, 'label' => RailForge::Core::Units::LABELS[unit_sym] }
      end

      def effective_unit(data_unit)
        unit = data_unit.to_s
        unit = 'mm' unless RailForge::Core::Units::UNIT_KEYS.include?(unit)
        unit = resolve_model_unit['resolved'] if unit == 'auto'
        unit
      end

      # ---- selection detection -------------------------------------------

      # Collects edge endpoint pairs. Loose edges pass through; edges one
      # level deep inside selected groups/instances are transformed to
      # world coordinates, so picking a group of lines just works.
      def collect_edge_pairs(selection)
        pairs = []

        selection.grep(Sketchup::Edge).each do |edge|
          pairs.push([edge.start.position.to_a, edge.end.position.to_a])
        rescue StandardError
          nil
        end

        containers = selection.grep(Sketchup::Group) + selection.grep(Sketchup::ComponentInstance)
        containers.each do |container|
          tr = container.transformation rescue nil
          ents =
            if container.is_a?(Sketchup::Group)
              begin
                container.entities
              rescue StandardError
                nil
              end
            else
              begin
                container.definition ? container.definition.entities : nil
              rescue StandardError
                nil
              end
            end
          next if ents.nil? || tr.nil?

          ents.grep(Sketchup::Edge).each do |edge|
            pa = edge.start.position
            pb = edge.end.position
            pairs.push([pa.transform(tr).to_a, pb.transform(tr).to_a])
          rescue StandardError
            nil
          end
        end
        pairs.compact
      end

      # SketchUp's HtmlDialog callbacks do not return values to JavaScript,
      # so every result the UI needs is also pushed as an event.
      def on_detect_selection
        result = detect_selection_data
        push_js('setPathStats', result)
        result
      end

      def detect_selection_data
        model = Sketchup.active_model
        pairs = collect_edge_pairs(model.selection)
        if pairs.empty?
          return { 'ok' => false, 'message' => 'Select one or more connected edges first.',
                   'edges' => 0, 'paths' => 0, 'totalIn' => 0.0, 'loops' => 0 }
        end

        paths = RailForge::Core::Planner.chain_paths(pairs)
        total = 0.0
        loops = 0
        paths.each do |pts|
          pl = RailForge::Core::Polyline.new(pts)
          total += pl.length
          loops += 1 if !pl.empty? && RailForge::Core::V3.dist(pl.points.first, pl.points.last) < 0.05
        end
        { 'ok' => true, 'edges' => pairs.length, 'paths' => paths.length, 'totalIn' => total.round(3), 'loops' => loops }
      end

      # ---- component browsing --------------------------------------------

      def on_browse_component
        path = UI.openpanel('Select Railing Component Profile', '', '*.skp')
        return unless path && !path.to_s.empty?

        @mem.add_recent!(path)
        push_js('setComponentPath', path)
        push_js('setMemoryState', memory_state_payload)

        info = comp_info_for(path)
        push_js('setComponentInfo', info)
      end

      def on_comp_info(path)
        info = comp_info_for(path.to_s)
        @mem.add_recent!(path.to_s) if info.is_a?(Hash) && info['ok']
        push_js('setComponentInfo', info)
        info
      end

      # Loads (or reuses) a component definition and reports its metrics.
      def comp_info_for(path)
        return { 'ok' => false, 'error' => 'Empty path.' } if path.to_s.empty?

        model = Sketchup.active_model
        clean = File.basename(path.to_s, '.*')
        defn = model.definitions.find { |d| d.name == clean }
        defn = load_definition(model, path.to_s) if defn.nil?
        return { 'ok' => false, 'error' => "Could not load #{clean}." } if defn.nil?

        bbox = defn.bounds rescue nil
        return { 'ok' => false, 'error' => 'Component has no bounds.' } if bbox.nil?

        dx = bbox.width.to_f
        dy = bbox.height.to_f
        dz = bbox.depth.to_f
        { 'ok' => true, 'w' => dx.round(4), 'h' => dy.round(4), 'd' => dz.round(4),
          'longAxisY' => dy > dx, 'name' => clean }
      rescue StandardError => e
        { 'ok' => false, 'error' => e.message }
      end

      # ---- license --------------------------------------------------------

      def send_license_status
        lic = @mem.license || {}
        stored_key = lic['key'].to_s
        stored_email = lic['email'].to_s
        local = RailForge::Plugin::Hardware.id
        res =
          if stored_key.empty?
            { valid: false, message: '' }
          else
            RailForge::Core::Licenses.validate(stored_key, stored_email,
                                               local_hwid: local, stored_hwid: lic['hwid'].to_s)
          end

        if res[:valid]
          push_js('setLicenseStatus', {
                    'valid' => true, 'user' => res[:user].to_s, 'type' => res[:type].to_s,
                    'expires' => res[:expires].to_s, 'activated' => lic['activated'].to_s, 'error' => ''
                  })
        else
          push_js('setLicenseStatus',
                  { 'valid' => false, 'user' => '', 'type' => '', 'expires' => '', 'activated' => '', 'error' => res[:message].to_s })
        end
      end

      def on_activation_offline(email, key)
        res = RailForge::Core::Licenses.validate(
          key.to_s, email.to_s,
          local_hwid: RailForge::Plugin::Hardware.id, stored_hwid: ''
        )
        if res[:valid]
          store_license!(email.to_s, key.to_s)
          send_license_status
        else
          send_license_error(res[:message].to_s)
        end
      end

      def on_activation_success(email, key)
        # Re-verify signature locally: never trust server output blindly.
        res = RailForge::Core::Licenses.validate(
          key.to_s, email.to_s,
          local_hwid: RailForge::Plugin::Hardware.id, stored_hwid: ''
        )
        if res[:valid]
          store_license!(email.to_s, key.to_s)
          send_license_status
        else
          send_license_error(res[:message].to_s)
        end
      end

      def send_license_error(msg)
        push_js('setLicenseStatus',
                { 'valid' => false, 'user' => '', 'type' => '', 'expires' => '', 'activated' => '', 'error' => msg })
      end

      def store_license!(email, key)
        @mem.set_license!(email, key, RailForge::Plugin::Hardware.id, Date.today.to_s)
        log_line("License stored for #{email}.")
      end

      def deactivate_license
        @mem.clear_license!
        send_license_status
      end

      # Imports an old plaintext license (Archinsights Railing Suite) into
      # the encrypted vault, then blanks the old registry entries.
      def migrate_legacy_license
        return unless (@mem.license || {}).to_a.empty?

        stored_key = Sketchup.read_default(LEGACY_NS, 'license_key', '') rescue ''
        stored_email = Sketchup.read_default(LEGACY_NS, 'license_email', '') rescue ''
        return if stored_key.to_s.empty? || stored_email.to_s.empty?

        res = RailForge::Core::Licenses.validate(stored_key, stored_email,
                                                 local_hwid: RailForge::Plugin::Hardware.id, stored_hwid: '')
        if res[:valid]
          activated = Sketchup.read_default(LEGACY_NS, 'license_activated_at', Date.today.to_s) rescue Date.today.to_s
          @mem.set_license!(stored_email, stored_key, RailForge::Plugin::Hardware.id, activated.to_s)
          %w[license_key license_email license_hwid license_activated_at].each do |k|
            Sketchup.write_default(LEGACY_NS, k, '') rescue nil
          end
          log_line('Migrated legacy license into encrypted storage.')
        end
      rescue StandardError => e
        log_line("Legacy migration error: #{e.message}")
      end

      # ---- memory / presets ------------------------------------------------

      def on_save_preset(name, data_json)
        data = if data_json.is_a?(Hash)
                 data_json
               else
                 JSON.parse(data_json.to_s) rescue nil
               end
        data = { 'note' => name.to_s } if data.nil?
        ok, msg = @mem.save_preset!(name.to_s, data)
        result = { 'ok' => ok, 'message' => ok ? "Preset \"#{name}\" saved." : (msg || 'Save failed.') }
        push_js('setMemoryState', memory_state_payload)
        push_js('onPresetSaved', result)
        result
      end

      def on_delete_preset(name)
        @mem.delete_preset!(name.to_s)
        push_js('setMemoryState', memory_state_payload)
        { 'ok' => true, 'message' => 'Preset deleted.' }
      end

      def on_clear_recents
        @mem.clear_recents!
        push_js('setMemoryState', memory_state_payload)
        { 'ok' => true }
      end

      def on_set_ui(hash)
        hash = JSON.parse(hash.to_s) if hash.is_a?(String) rescue nil
        hash = {} unless hash.is_a?(Hash)
        @mem.set_ui_pref!(hash)
        push_js('setMemoryState', memory_state_payload)
        @mem.ui_pref
      end

      def memory_state_payload
        {
          'last' => @mem.last_settings.is_a?(Hash) ? @mem.last_settings : {},
          'presets' => @mem.presets,
          'recents' => @mem.recents,
          'updater' => @mem.updater_config,
          'ui' => @mem.ui_pref
        }
      end

      # ---- updater -------------------------------------------------------

      def on_save_updater_config(repo, auto)
        return @mem.updater_config unless @updater

        current = @mem.updater_config['repo'].to_s
        repo = sanitize_repo_input(repo)
        repo = current if repo.empty? # repo is private/config-free for users
        @mem.set_updater_config!('repo' => repo, 'auto' => auto.to_s == 'true' || auto == true)
        push_js('setUpdaterConfig', @mem.updater_config)
        @mem.updater_config
      end

      def sanitize_repo_input(repo)
        repo.to_s.strip.sub(%r{\Ahttps?://github\.com/}i, '').sub(/\.git\z/i, '').strip
      end

      def on_updater_start(repo, auto_dl)
        return nil unless @updater

        repo = sanitize_repo_input(repo)
        repo = @mem.updater_config['repo'].to_s if repo.empty?
        repo = RailForge::Plugin::Updater::DEFAULT_REPO if repo.empty?
        @mem.set_updater_config!('repo' => repo)
        conf = @mem.updater_config
        push_js('setUpdaterConfig', conf)
        temp_dir =
          begin
            Sketchup.temp_dir
          rescue StandardError
            Dir.tmpdir
          end
        @updater.start_check_and_download(repo, temp_dir, download_now: auto_dl == true || auto_dl.to_s == 'true')
        push_js('setUpdaterState', @updater.snapshot)
        @updater.snapshot
      end

      def updater_install
        unless @updater
          return { ok: false, error: 'Updates are managed by the Extension Warehouse.' }
        end

        result = @updater.install_now # main thread by construction
        push_js('setUpdaterState', @updater.snapshot)
        push_js('onInstallResult', result)
        result
      end

      def open_release_page(url)
        UI.openURL(url.to_s) if url.to_s.start_with?('https://github.com/')
      end

      def open_log
        if File.exist?(@log_path)
          begin
            system('cmd', '/c', 'start', '', @log_path)
          rescue StandardError
            UI.messagebox("Debug log: #{@log_path}")
          end
        else
          UI.messagebox("No debug log yet.\n#{@log_path}")
        end
      end

      # ---- logging ---------------------------------------------------------

      def log_line(msg)
        File.open(@log_path, 'a') { |f| f.write("[#{Time.now.strftime('%Y-%m-%d %H:%M:%S')}] #{msg}\n") }
      rescue StandardError
        nil
      end

      # =====================================================================
      # GENERATION ENGINE
      # =====================================================================

      # Rails/panels/frames are wide along the run and get exploded +
      # warped; posts/pickets/balusters stay rigid. The extents are
      # measured after the instance transform, so a component authored
      # sideways is classified correctly too.
      def instance_run_extents(inst)
        defn = get_definition(inst)
        return nil if defn.nil?

        bb = defn.bounds rescue nil
        return nil if bb.nil?

        tr = inst.transformation rescue nil
        return nil if tr.nil?

        xs = []
        ys = []
        zs = []
        [bb.min.x, bb.max.x].each do |x|
          [bb.min.y, bb.max.y].each do |y|
            [bb.min.z, bb.max.z].each do |z|
              p = Geom::Point3d.new(x, y, z).transform(tr)
              xs.push(p.x)
              ys.push(p.y)
              zs.push(p.z)
            end
          end
        end
        { x: xs.max - xs.min, y: ys.max - ys.min, z: zs.max - zs.min }
      end

      def is_rail_group?(inst)
        e = instance_run_extents(inst)
        return false if e.nil?

        # Long along the run direction, and not a tall vertical assembly.
        e[:x] > 8.0 && e[:x] >= e[:z] * 0.5
      end

      def get_definition(entity)
        if entity.is_a?(Sketchup::ComponentInstance)
          entity.definition
        elsif entity.is_a?(Sketchup::Group)
          entity.definition rescue entity.entities.parent
        else
          nil
        end
      end

      def generate(data)
        result = generate_impl(data)
        push_js('onGenerated', result)
        result
      end

      def generate_impl(data)
        data = {} unless data.is_a?(Hash)
        log_line('===== Generate requested =====')
        log_line(data.to_json)

        # 0) License gate (encrypted vault)
        lic = @mem.license || {}
        local_hwid = RailForge::Plugin::Hardware.id
        if (lic['key'] || '').to_s.empty?
          log_line('License not activated.')
          return { 'ok' => false, 'error' => 'License not activated. Open RailForge and activate first.' }
        end
        chk = RailForge::Core::Licenses.validate(lic['key'].to_s, lic['email'].to_s,
                                                 local_hwid: local_hwid, stored_hwid: lic['hwid'].to_s)
        unless chk[:valid]
          log_line("License validation failed: #{chk[:message]}")
          send_license_status
          return { 'ok' => false, 'error' => chk[:message] }
        end

        model = Sketchup.active_model
        pairs = collect_edge_pairs(model.selection)
        if pairs.empty?
          log_line('No connected path selected.')
          return { 'ok' => false, 'error' => 'Select a continuous path (connected edges) first.' }
        end

        comp_path = data['compPath'].to_s
        if comp_path.empty? || !File.exist?(comp_path)
          log_line("Invalid component path: #{comp_path}")
          return { 'ok' => false, 'error' => 'Pick a valid .skp railing component first.' }
        end

        # ---- settings -------------------------------------------------------
        unit = effective_unit(data['unit'])
        target_height = parse_in(data['heightRaw'], unit, 36.0)
        lateral_off = parse_in(data['lateralRaw'], unit, 0.0)
        vertical_off = parse_in(data['verticalRaw'], unit, 0.0)
        corner_deg = clamp_f(to_f(data['cornerAngleDeg'], 30.0), 1.0, 179.0)
        corner_rad = corner_deg * Math::PI / 180.0
        weld = data['weldCorners'].to_s != 'false' && data['weldCorners'] != false
        twist_deg = clamp_f(to_f(data['twistDeg'], 0.0), -360.0, 360.0)
        post_mode = data['postMode'] == 'perp' ? 'perp' : 'plumb'
        lock_aspect = data['lockAspect'].to_s != 'false' && data['lockAspect'] != false
        end_behavior = data['endBehavior'] == 'distribute' ? 'distribute' : 'trim'

        bend_mode = data['bendMode'].to_s
        bend_spacing = bend_mode == 'custom' ? parse_in(data['bendRaw'], 'in', 6.0) : to_f(bend_mode, 6.0)
        bend_spacing = clamp_f(bend_spacing, 0.5, 48.0)

        log_line("unit=#{unit} height=#{target_height} bend=#{bend_spacing} corner=#{corner_deg}deg " \
                 "weld=#{weld} twist=#{twist_deg} post=#{post_mode} lat=#{lateral_off} vert=#{vertical_off}")

        target_height = 1.0 if target_height < 0.01

        model.start_operation('RailForge Generate', true)
        progress(8, 'Loading component...') if @dialog
        begin
          railing_def = load_definition(model, comp_path)
          if railing_def.nil?
            log_line('Component load failed.')
            model.abort_operation
            return { 'ok' => false, 'error' => 'Could not load the component asset file.' }
          end

          bbox = railing_def.bounds
          dim_x = bbox.width.to_f
          dim_y = bbox.height.to_f
          dim_z = bbox.depth.to_f

          # Component authored sideways (long axis on Y) rotates 90 deg.
          needs_90_rotation = dim_y > dim_x
          orig_width = needs_90_rotation ? dim_y : dim_x
          orig_height = dim_z
          orig_width = 1.0 if orig_width < 0.01
          orig_height = 1.0 if orig_height < 0.01

          height_scale = target_height / orig_height
          width_scale = lock_aspect ? height_scale : 1.0
          width_scale = 0.01 if width_scale < 0.01
          height_scale = 0.01 if height_scale < 0.01
          module_length = orig_width * width_scale

          # ---- planning ------------------------------------------------------
          progress(18, 'Planning paths...') if @dialog
          paths = RailForge::Core::Planner.chain_paths(pairs)
          if paths.empty?
            log_line('No valid paths traced from the selection.')
            model.abort_operation
            return { 'ok' => false, 'error' => 'No valid paths traced from the selection.' }
          end

          runs = []
          paths.each { |pts| runs.concat(RailForge::Core::Planner.split_runs(pts, corner_rad)) }
          corners = railforge_weld_enabled_corners(weld, runs)
          polylines = runs.map { |pts| RailForge::Core::Polyline.new(pts) }

          total_modules = 0
          steps_per_run = []
          slices_per_run = []
          polylines.each do |pl|
            steps = RailForge::Core::Planner.build_steps(pl.length, orig_width, end_behavior, width_scale)
            steps_per_run.push(steps)
            slices_per_run.push(RailForge::Core::Planner.slice_positions(pl.length, bend_spacing))
            total_modules += steps.length
          end
          total_length = polylines.map(&:length).sum.round(3)
          log_line("paths=#{paths.length} runs=#{runs.length} modules=#{total_modules} len=#{total_length}")

          progress(26, 'Building modules...') if @dialog

          # ---- geometry ------------------------------------------------------
          master_group = model.active_entities.add_group
          master_group.name = RailForge::NAME
          entities = master_group.entities

          z_axis_world = Geom::Vector3d.new(0, 0, 1)
          origin = Geom::Point3d.new(0, 0, 0)

          runs_count = runs.size
          runs.each_with_index do |_pts, r_idx|
            pl = polylines[r_idx]
            next if pl.empty? || pl.length < 0.1

            steps = steps_per_run[r_idx]
            next if steps.empty?

            run_group = entities.add_group
            run_group.name = format('RF_Run_%02d', r_idx + 1)
            run_entities = run_group.entities

            # 1) Place all modules in a straight horizontal line (local x),
            #    component origin aligned to the baseline path.
            steps.each_with_index do |step, _s_idx|
              start_x = step[:start_dist]
              x_scale = [step[:x_scale], 0.01].max

              tr_trans = Geom::Transformation.new(Geom::Point3d.new(start_x, 0, 0))
              if needs_90_rotation
                tr_scale = Geom::Transformation.scaling(width_scale, x_scale, height_scale)
                tr_pre_rot = Geom::Transformation.rotation(origin, z_axis_world, -Math::PI / 2.0)
                tr_final = tr_trans * tr_pre_rot * tr_scale
              else
                tr_scale = Geom::Transformation.scaling(x_scale, width_scale, height_scale)
                tr_final = tr_trans * tr_scale
              end
              run_entities.add_instance(railing_def, tr_final)
            end
            progress(30, "Modules placed (run #{r_idx + 1}/#{runs_count})") if @dialog

            # 2) Explode rails/panels recursively; keep posts/pickets rigid.
            #    Each descendant is re-classified on its own, never forced:
            #    force-exploding a module would also destroy the rigid posts
            #    nested inside it.
            explode_queue = []
            (run_entities.grep(Sketchup::ComponentInstance) + run_entities.grep(Sketchup::Group)).each do |inst|
              explode_queue.push(inst)
            end
            until explode_queue.empty?
              inst = explode_queue.shift
              next unless inst.valid?
              next unless is_rail_group?(inst)

              children = inst.explode rescue nil
              next if children.nil?

              children.each do |child|
                if child.is_a?(Sketchup::ComponentInstance) || child.is_a?(Sketchup::Group)
                  explode_queue.push(child)
                end
              end
            end

            # 3) Trim mode: slice the unwarped flat geometry at x = length.
            if end_behavior == 'trim' && pl.length < steps.size * module_length
              trim_slice(run_entities, pl.length)
            end
            progress(45 + (10 * r_idx / [runs_count, 1].max), 'Trimming ends...') if @dialog

            # 4) Bend subdivision: intersect slice planes along the run so
            #    longitudinal faces bend smoothly instead of stretching.
            subdivide_for_bend(run_entities, slices_per_run[r_idx], pl.length)
            progress(55 + (10 * r_idx / [runs_count, 1].max), "Bend subdivision (run #{r_idx + 1})") if @dialog

            # 5) Warp loose geometry + rigid instances along the path.
            warp_run(run_entities, pl, corners, r_idx, {
                       lateral: lateral_off, vertical: vertical_off,
                       twist_deg: twist_deg, post_mode: post_mode, weld: weld
                     })
            progress(60 + (25 * (r_idx + 1) / [runs_count, 1].max), "Warped run #{r_idx + 1}/#{runs_count}") if @dialog
          end

          model.commit_operation
          log_line('Generation committed.')

          # ---- memory: remember settings ----------------------------------
          save_last_settings(data)

          result = { 'ok' => true, 'runs' => runs_count, 'modules' => total_modules,
                     'lengthIn' => total_length, 'corners' => corners.length,
                     'unit' => unit, 'message' => "Generated #{total_modules} modules along #{runs_count} run(s)." }
          progress(100, 'Done.') if @dialog
          result
        rescue StandardError => e
          model.abort_operation
          log_line("ERROR: #{e.class}: #{e.message}\n#{(e.backtrace || [])[0, 8].join("\n")}")
          { 'ok' => false, 'error' => e.message }
        end
      end

      def railforge_weld_enabled_corners(weld, runs)
        return [] unless weld

        RailForge::Core::Planner.corners_between(runs, 0.05)
      end

      def load_definition(model, path)
        filename_clean = File.basename(path, '.*')
        defn = model.definitions.find { |d| d.name == filename_clean }
        return defn unless defn.nil?

        begin
          model.definitions.load(path.gsub('/', '\\'))
        rescue StandardError
          begin
            model.definitions.load(path)
          rescue StandardError
            nil
          end
        end
      end

      def parse_in(raw, unit, default)
        val = RailForge::Core::Units.parse_to_inches(raw, unit)
        val.nil? ? default : val
      end

      def to_f(val, default)
        f = Float(val) rescue nil
        f.nil? ? default : f
      end

      def clamp_f(v, lo, hi)
        v = lo if v < lo
        v = hi if v > hi
        v
      end

      # Vertical cut plane at x=+length for the trim end-behavior.
      def trim_slice(run_entities, length)
        cut_group = run_entities.add_group
        size = 500.0
        face = cut_group.entities.add_face(
          Geom::Point3d.new(length, -size, -size),
          Geom::Point3d.new(length, size, -size),
          Geom::Point3d.new(length, size, size),
          Geom::Point3d.new(length, -size, size)
        ) rescue nil
        if face
          run_entities.intersect_with(true, Geom::Transformation.new, run_entities,
                                      Geom::Transformation.new, false, cut_group.entities.to_a)
          cut_group.erase!
        else
          cut_group.erase! if cut_group.valid?
        end

        trim_entities_beyond(run_entities, length.to_f, 0.01)
      rescue StandardError => e
        log_line("Trim slice warning: #{e.message}")
      end

      # Removes every face/edge that lies at or past the vertical cut plane.
      # Faces exactly ON the plane are the new end caps and are kept; faces
      # with any vertex before the plane are kept (intersect_with split
      # them). Recurses into groups so nested rail geometry is trimmed too,
      # while rigid posts are removed only when fully beyond the cut.
      def trim_entities_beyond(entities, length, tol)
        doomed = []
        entities.each do |ent|
          next unless ent.valid?

          case ent
          when Sketchup::Edge
            xa = ent.start.position.x
            xb = ent.end.position.x
            on_plane = (xa - length).abs <= tol && (xb - length).abs <= tol
            doomed.push(ent) if !on_plane && xa >= length - tol && xb >= length - tol
          when Sketchup::Face
            xs = ent.vertices.map { |v| v.position.x }
            next if xs.empty?

            on_plane = xs.all? { |x| (x - length).abs <= tol }
            doomed.push(ent) if !on_plane && xs.all? { |x| x >= length - tol }
          when Sketchup::Group
            bb = ent.bounds
            if bb.min.x > length + tol
              doomed.push(ent)
            elsif bb.max.x >= length - tol
              trim_entities_beyond(ent.entities, length, tol)
            end
          when Sketchup::ComponentInstance
            bb = ent.bounds
            doomed.push(ent) if bb.min.x > length + tol
          end
        end
        entities.erase_entities(doomed) unless doomed.empty?
      rescue StandardError => e
        log_line("Trim cleanup warning: #{e.message}")
      end

      # Intersect vertical slice planes into geometry so bending is smooth.
      def subdivide_for_bend(run_entities, slice_xs, run_length)
        return if slice_xs.empty?
        return unless run_length > 0.2

        cut_group = run_entities.add_group
        size = 500.0
        slice_xs.each do |x_slice|
          cut_group.entities.add_face(
            Geom::Point3d.new(x_slice, -size, -size),
            Geom::Point3d.new(x_slice, size, -size),
            Geom::Point3d.new(x_slice, size, size),
            Geom::Point3d.new(x_slice, -size, size)
          ) rescue nil
        end
        if cut_group.entities.grep(Sketchup::Face).length.positive?
          run_entities.intersect_with(true, Geom::Transformation.new, run_entities,
                                      Geom::Transformation.new, false, cut_group.entities.to_a)
        end
        cut_group.erase!
      rescue StandardError => e
        log_line("Bend subdivision warning: #{e.message}")
        cut_group.erase! if cut_group rescue nil
      end

      # Per-vertex tangent warping with miter corners and rigid posts.
      def warp_run(run_entities, pl, corners, r_idx, opts)
        corner_start_idx = 24.0
        vertices = []
        rigid_instances = []

        run_entities.each do |ent|
          next unless ent.valid?
          if ent.is_a?(Sketchup::Edge)
            vertices.push(ent.start)
            vertices.push(ent.end)
          elsif ent.is_a?(Sketchup::Face)
            vertices.concat(ent.vertices)
          elsif ent.is_a?(Sketchup::Group) || ent.is_a?(Sketchup::ComponentInstance)
            rigid_instances.push(ent)
          end
        end
        vertices.uniq!

        corner_at_start = corners.find { |c| c[:run_idx_b] == r_idx }
        corner_at_end = corners.find { |c| c[:run_idx_a] == r_idx }
        run_len = [pl.length, 1.0e-6].max

        # ---- loose vertices -------------------------------------------
        move_pts = []
        move_vecs = []

        vertices.each do |v|
          next unless v.valid?

          pos = v.position.to_a
          x = pos[0]
          x_clamped = [[x, 0.0].max, run_len].min
          pt, tangent = pl.sample_at(x_clamped)

          frame = unit_frame(tangent)
          xaxis = frame[:x]
          yaxis = frame[:y]
          zaxis = frame[:z]

          # Twist along path (progressive rotation about the tangent).
          if opts[:twist_deg].abs > 1.0e-9
            ang = opts[:twist_deg] * Math::PI / 180.0 * (x_clamped / run_len)
            yaxis = V3.add(V3.mul(yaxis, Math.cos(ang)), V3.mul(zaxis, Math.sin(ang)))
            yaxis = V3.norm(yaxis)
            zaxis = V3.norm_or(V3.cross(xaxis, yaxis), V3.cross([0, 0, 1], xaxis))
          end

          pt_new = pt
          pt_new = V3.add(pt_new, V3.mul(yaxis, pos[1] + opts[:lateral]))
          pt_new = V3.add(pt_new, V3.mul(zaxis, pos[2]))
          pt_new = V3.add(pt_new, V3.mul([0, 0, 1], opts[:vertical])) if opts[:vertical] != 0.0

          # ---- miter projection at corners (smooth glued joints) --------
          factor = 0.0
          corner = nil
          if corner_at_start && x_clamped < corner_start_idx
            factor = 1.0 - (x_clamped / corner_start_idx)
            corner = corner_at_start
          elsif corner_at_end && (run_len - x_clamped) < corner_start_idx
            factor = 1.0 - ((run_len - x_clamped) / corner_start_idx)
            corner = corner_at_end
          end

          if factor > 0.0 && corner
            miter = corner[:miter]
            to_v_corner = V3.sub(pt_new, corner[:vertex])
            denom = V3.dot(xaxis, miter)
            if denom.abs > 0.05
              t = -V3.dot(to_v_corner, miter) / denom
              if t.abs < corner_start_idx
                pt_new = V3.add(pt_new, V3.mul(xaxis, t * factor))
              end
            end
          end

          move_pts.push(v.position)
          move_vecs.push(Geom::Vector3d.new(pt_new[0] - pos[0], pt_new[1] - pos[1], pt_new[2] - pos[2]))
        end

        run_entities.transform_by_vectors(move_pts, move_vecs) unless move_pts.empty?

        # ---- rigid instances (posts / balusters) ------------------------
        rigid_instances.each do |inst|
          next unless inst.valid?

          warp_rigid(inst, pl, opts, run_len)
        end
      rescue StandardError => e
        log_line("Warp warning (run): #{e.message}")
      end

      # Orthonormal frame from a tangent: keeps rails horizontal and the
      # profile perpendicular to slope.
      def unit_frame(tangent)
        xaxis = V3.norm_or(tangent, [1.0, 0.0, 0.0])
        if xaxis[2].abs > 0.999
          yaxis = [0.0, 1.0, 0.0]
          zaxis = [0.0, 0.0, 1.0]
          { x: xaxis, y: yaxis, z: zaxis }
        else
          z_ref = [0.0, 0.0, 1.0]
          yaxis = V3.norm(V3.cross(z_ref, xaxis))
          zaxis = V3.norm(V3.cross(xaxis, yaxis))
          { x: xaxis, y: yaxis, z: zaxis }
        end
      end

      def warp_rigid(inst, pl, opts, run_len)
        tr = inst.transformation
        origin = tr.origin
        x = origin.x
        y = origin.y
        z = origin.z

        x_clamped = [[x, 0.0].max, run_len].min
        pt, tangent = pl.sample_at(x_clamped)

        z_world = [0.0, 0.0, 1.0]
        if opts[:post_mode] == 'perp'
          frame = unit_frame(tangent)
          xaxis = frame[:x]
          yaxis = frame[:y]
          zaxis = frame[:z]
          if opts[:twist_deg].abs > 1.0e-9
            ang = opts[:twist_deg] * Math::PI / 180.0 * (x_clamped / run_len)
            yaxis = V3.add(V3.mul(yaxis, Math.cos(ang)), V3.mul(zaxis, Math.sin(ang)))
            yaxis = V3.norm(yaxis)
            zaxis = V3.norm_or(V3.cross(xaxis, yaxis), zaxis)
          end
        else
          # Plumb posts: stay strictly vertical while following the path.
          horiz = V3.norm_or([tangent[0], tangent[1], 0.0], tangent)
          xaxis = horiz
          yaxis = V3.norm_or(V3.cross(z_world, xaxis), [0.0, 1.0, 0.0])
          zaxis = z_world
        end

        pt_warped = pt
        pt_warped = V3.add(pt_warped, V3.mul(yaxis, y + opts[:lateral]))
        pt_warped = V3.add(pt_warped, V3.mul(zaxis, z))
        pt_warped = V3.add(pt_warped, V3.mul(z_world, opts[:vertical])) if opts[:vertical] != 0.0

        arr = tr.to_a
        arr[12] = 0.0
        arr[13] = 0.0
        arr[14] = 0.0
        tr_rot_scale = Geom::Transformation.new(arr)
        tr_align = Geom::Transformation.new(
          Geom::Vector3d.new(xaxis[0], xaxis[1], xaxis[2]),
          Geom::Vector3d.new(yaxis[0], yaxis[1], yaxis[2]),
          Geom::Vector3d.new(zaxis[0], zaxis[1], zaxis[2]),
          Geom::Point3d.new(pt_warped[0], pt_warped[1], pt_warped[2])
        )
        inst.transformation = tr_align * tr_rot_scale
      rescue StandardError => e
        log_line("Rigid warp warning: #{e.message}")
      end

      # Remembers the last used settings (memory feature). Honors the
      # user's "Remember last settings" toggle (ui.remember, default on).
      LAST_KEYS = %w[compPath unit heightRaw endBehavior lockAspect bendMode bendRaw
                     cornerAngleDeg weldCorners twistDeg postMode lateralRaw verticalRaw].freeze
      def save_last_settings(data)
        return if @mem.ui_pref['remember'].to_s == 'false'

        snapshot = {}
        LAST_KEYS.each do |k|
          snapshot[k] = data[k] unless data[k].nil?
        end
        snapshot['savedAt'] = Time.now.to_i
        @mem.set_last_settings!(snapshot)
        push_js('setMemoryState', memory_state_payload)
      rescue StandardError
        nil
      end

      # =====================================================================
      # PREPARE TOOL (authoring helper for custom railing components)
      # =====================================================================

      def prepare_active_model
        model = Sketchup.active_model
        entities = model.entities
        instances = entities.grep(Sketchup::Group) + entities.grep(Sketchup::ComponentInstance)
        if instances.empty? && entities.grep(Sketchup::Face).empty? && entities.grep(Sketchup::Edge).empty?
          UI.messagebox('RailForge: No geometry found in the active workspace to prepare!')
          return
        end

        model.start_operation('RailForge Prepare Component', true)
        begin
          instances.each { |g| g.explode rescue nil }

          faces = entities.grep(Sketchup::Face)
          edges = entities.grep(Sketchup::Edge)

          total_bounds = Geom::BoundingBox.new
          (faces + edges).each { |ent| total_bounds.add(ent.bounds) }

          length_is_y = total_bounds.height > total_bounds.width
          total_length = length_is_y ? total_bounds.height : total_bounds.width

          # Group loose geometry into connected islands.
          unvisited = faces + edges
          islands = []
          until unvisited.empty?
            seed = unvisited.shift
            island = [seed]
            queue = [seed]
            until queue.empty?
              curr = queue.shift
              neighbors = []
              if curr.is_a?(Sketchup::Face)
                neighbors.concat(curr.edges)
                neighbors.concat(curr.vertices.map { |v| v.edges }.flatten.uniq)
              elsif curr.is_a?(Sketchup::Edge)
                neighbors.concat(curr.faces)
                neighbors.push(curr.start, curr.end)
                neighbors.concat(curr.start.faces + curr.end.faces)
                neighbors.concat(curr.start.edges + curr.end.edges)
              end
              neighbors.uniq!
              neighbors.each do |n|
                if unvisited.include?(n)
                  unvisited.delete(n)
                  island.push(n)
                  queue.push(n)
                end
              end
            end
            islands.push(island)
          end

          # Vertical posts/pickets become rigid groups; rails stay loose.
          islands.each_with_index do |island, idx|
            island_ents = island.select { |e| e.is_a?(Sketchup::Face) || e.is_a?(Sketchup::Edge) }
            next if island_ents.empty?

            island_bounds = Geom::BoundingBox.new
            island_ents.each { |e| island_bounds.add(e.bounds) }
            island_len = length_is_y ? island_bounds.height : island_bounds.width

            if island_len < 0.3 * total_length || island_len < 12.0
              new_group = entities.add_group(island_ents)
              new_group.name = format('RF_Rigid_%03d', idx + 1)
            end
          end

          # Align the run start to the model origin.
          start_pt =
            if length_is_y
              Geom::Point3d.new(total_bounds.min.x + total_bounds.width / 2.0,
                                total_bounds.min.y, total_bounds.min.z)
            else
              Geom::Point3d.new(total_bounds.min.x,
                                total_bounds.min.y + total_bounds.height / 2.0, total_bounds.min.z)
            end
          translation = Geom::Point3d.new(0, 0, 0) - start_pt
          if translation.length > 0.01
            tr = Geom::Transformation.translation(translation)
            entities.transform_entities(tr, entities.to_a)
          end

          model.commit_operation
          UI.messagebox('RailForge: component prepared and aligned to the model origin.')
        rescue StandardError => e
          model.abort_operation
          UI.messagebox("RailForge preparation failed: #{e.message}")
        end
      end
    end

    # ---- registration ---------------------------------------------------

    def self.setup!
      return if @registered

      @registered = true
      app = Controller.instance

      cmd_open = UI::Command.new('Open RailForge Pro') { app.show_dialog }
      cmd_open.tooltip = RailForge::NAME
      cmd_open.status_bar_text = 'Generate architectural railings along any path'
      cmd_open.menu_text = 'Open RailForge Pro'

      cmd_prepare = UI::Command.new('Prepare Railing Component') { app.prepare_active_model }
      cmd_prepare.tooltip = 'Prepare Railing Component'
      cmd_prepare.status_bar_text = 'Group posts, leave rails loose, align origin'
      cmd_prepare.menu_text = 'Prepare Railing Component'

      icon_root = File.join(RailForge::PLUGIN_ROOT, 'railforge', 'assets')
      set_icons(cmd_open, icon_root, 'railforge_open')
      set_icons(cmd_prepare, icon_root, 'railforge_prepare')

      menu = UI.menu('Plugins').add_submenu(RailForge::NAME)
      menu.add_item(cmd_open)
      menu.add_item(cmd_prepare)
      unless RailForge::WAREHOUSE
        menu.add_item('Check for Updates') do
          app.show_dialog
          app.push_js('openUpdates')
        end
      end

      toolbar = UI::Toolbar.new(RailForge::NAME)
      toolbar.add_item(cmd_open)
      toolbar.add_item(cmd_prepare)
      toolbar.restore
      @app = app
    end

    def self.set_icons(cmd, icon_root, base)
     %i[small_icon large_icon].each do |attr|
        size = attr == :small_icon ? '16' : '24'
        path = File.join(icon_root, "#{base}_#{size}.png")
        cmd.send(:"#{attr}=", path) if File.exist?(path)
      end
      svg = File.join(icon_root, "#{base}.svg")
      if File.exist?(svg) && !cmd.small_icon && !cmd.large_icon
        cmd.small_icon = svg
        cmd.large_icon = svg
      end
    end
  end
end
