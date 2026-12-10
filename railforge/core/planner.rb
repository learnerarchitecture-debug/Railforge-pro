# frozen_string_literal: true
# RailForge Pro -- Pure path planning:
#   * chain_paths      : convert loose picked edges into ordered paths
#   * split_runs       : split paths into straight-ish runs at corners
#   * build_steps      : module placement along a run (trim / distribute)
#   * slice_positions  : bend subdivision planes for smooth curves
#   * corners_between  : miter data between consecutive runs
#
# Everything is coordinate-key based (no SketchUp vertex identity), which
# keeps the planner usable both inside SketchUp and in the test harness.

require_relative 'common'
require_relative 'polyline'

module RailForge
  module Core
    module Planner
      KEY_TOL = 1.0e-3 # position snapping tolerance (inches)

      module_function

      # Snap a position to an integer hash key.
      def key_of(xyz)
        [(xyz[0] / KEY_TOL).round, (xyz[1] / KEY_TOL).round, (xyz[2] / KEY_TOL).round]
      end

      # +edge_pairs+ is an array of [[x,y,z],[x,y,z]] endpoint pairs
      # (one entry per picked edge, any orientation).
      # Returns paths as ordered arrays of [x,y,z] points. Open chains
      # are walked from their free ends first (junctions continue in the
      # direction that turns the least, so railings flow smoothly);
      # whatever remains forms closed loops.
      def chain_paths(edge_pairs)
        nodes = {}           # key => [x,y,z]
        adj = Hash.new { |h, k| h[k] = [] } # key => [{key:, eid:}]

        edge_pairs.each_with_index do |(pa, pb), eid|
          next if pa.nil? || pb.nil?

          ka = key_of(pa)
          kb = key_of(pb)
          next if ka == kb

          nodes[ka] = [pa[0].to_f, pa[1].to_f, pa[2].to_f]
          nodes[kb] = [pb[0].to_f, pb[1].to_f, pb[2].to_f]
          adj[ka].push({ key: kb, eid: eid })
          adj[kb].push({ key: ka, eid: eid })
        end
        return [] if nodes.empty?

        used = {} # eid => true (an edge can be traversed once)
        paths = []
        guard_max = (edge_pairs_pairs_count(edge_pairs) + 2) * 4

        # 1) open chains from degree-1 endpoints
        endpoints = nodes.keys.select { |k| adj[k].length == 1 }
        endpoints.each do |start_key|
          path = walk_chain(start_key, nodes, adj, used, guard_max: guard_max)
          paths.push(path) if path && path.length > 1
        end

        # 2) remaining cycles / leftovers
        nodes.keys.each do |start_key|
          path = walk_chain(start_key, nodes, adj, used, guard_max: guard_max)
          paths.push(path) if path && path.length > 1
        end

        paths
      end

      def edge_pairs_pairs_count(edge_pairs)
        edge_pairs.respond_to?(:size) ? edge_pairs.size : edge_pairs.length
      end

      # Walks one chain from +start_key+, consuming EDGES (not per-vertex
      # slots) as it goes. At junctions it prefers the neighbor that
      # continues the current travel direction with the smallest turn.
      def walk_chain(start_key, nodes, adj, used, guard_max:)
        pts = [nodes[start_key]]
        cur = start_key
        cur_dir = nil
        guard = guard_max

        loop do
          guard -= 1
          break if guard <= 0

          options = adj[cur].reject { |slot| used[slot[:eid]] }
          break if options.empty?

          chosen =
            if cur_dir.nil?
              options.first
            else
              options.min_by do |slot|
                d = V3.norm_or(V3.sub(nodes[slot[:key]], nodes[cur]), cur_dir)
                V3.angle_between(cur_dir, d)
              end
            end
          used[chosen[:eid]] = true

          next_pos = nodes[chosen[:key]]
          pts.push(next_pos)
          cur_dir = V3.norm_or(V3.sub(next_pos, nodes[cur]), cur_dir)
          cur = chosen[:key]
        end

        pts.length > 1 ? pts : nil
      end

      # Splits a path into runs where the corner angle between consecutive
      # segments exceeds +threshold_rad+.
      def split_runs(points, threshold_rad)
        return [points] if points.size <= 2

        runs = []
        current_run = [points[0], points[1]]
        prev_vector = V3.norm_or(V3.sub(points[1], points[0]), [1.0, 0.0, 0.0])

        (2...points.size).each do |i|
          pt_prev = points[i - 1]
          pt_curr = points[i]
          vec_curr = V3.norm_or(V3.sub(pt_curr, pt_prev), [1.0, 0.0, 0.0])
          angle = V3.angle_between(prev_vector, vec_curr)

          if angle > threshold_rad
            runs.push(current_run)
            current_run = [pt_prev, pt_curr]
          else
            current_run.push(pt_curr)
          end

          prev_vector = vec_curr
        end

        runs.push(current_run) if !current_run.empty?
        runs
      end

      # Module placement steps along a run of +length+ inches.
      # +orig_width+ is the unwrapped component width; +width_scale+
      # applies to the last trimmed module (aspect-locked tail).
      # Returns [{start_dist, end_dist, x_scale, is_last_trim}].
      def build_steps(length, orig_width, mode, width_scale)
        origin_dim = orig_width < 0.01 ? 0.01 : orig_width
        seg_len = origin_dim * width_scale
        return [] unless length > 0.01

        if mode == 'distribute'
          num_modules = (length / origin_dim).round
          num_modules = 1 if num_modules < 1
          step = length / num_modules
          (0...num_modules).map do |i|
            { start_dist: i * step, end_dist: (i + 1) * step,
              x_scale: step / origin_dim, is_last_trim: false }
          end
        else # trim
          steps = []
          current = 0.0
          while current < length - 0.01
            remaining = length - current
            is_last = remaining < seg_len + 0.05
            step_len = is_last ? remaining : seg_len
            break if step_len < 0.01

            steps.push({ start_dist: current, end_dist: current + step_len,
                         x_scale: is_last ? width_scale : step_len / origin_dim,
                         is_last_trim: is_last })
            current += step_len
          end
          steps
        end
      end

      # X positions for bend-subdivision slicing planes (capped to protect
      # performance on very long paths).
      def slice_positions(length, spacing)
        spacing = 12.0 if spacing < 0.2
        n = length < 0.2 ? 0 : (length / spacing).floor
        n = 2000 if n > 2000
        (1..n).map { |i| i * spacing }
      end

      # Miter data between consecutive runs that touch within +tol+.
      # For a closed loop the last and first run also meet, so a closure
      # corner is appended (run_idx_a = last, run_idx_b = 0).
      # Returns an array of corner hashes:
      #   vertex, run_idx_a, run_idx_b, dir_in, dir_out, miter, angle
      def corners_between(runs, tol = 0.05)
        corners = []
        (0...(runs.size - 1)).each do |i|
          corner = corner_data(runs[i], runs[i + 1], i, i + 1, tol)
          corners.push(corner) if corner
        end
        if runs.size > 1
          corner = corner_data(runs.last, runs.first, runs.size - 1, 0, tol)
          corners.push(corner) if corner
        end
        corners
      end

      def corner_data(run_a, run_b, idx_a, idx_b, tol)
        return nil if run_a.nil? || run_b.nil? || run_a.empty? || run_b.empty?
        return nil unless V3.dist(run_a.last, run_b.first) < tol

        pl_a = Polyline.new(run_a)
        pl_b = Polyline.new(run_b)
        return nil if pl_a.empty? || pl_b.empty?

        _, dir_in = pl_a.sample_at(pl_a.length)
        _, dir_out = pl_b.sample_at(0.0)
        bisector = V3.add(dir_in, dir_out)
        miter = V3.len(bisector) > 1.0e-6 ? V3.norm(bisector) : V3.cross(dir_in, [0.0, 0.0, 1.0])
        {
          vertex: run_a.last,
          run_idx_a: idx_a,
          run_idx_b: idx_b,
          dir_in: dir_in,
          dir_out: dir_out,
          miter: miter,
          angle: V3.angle_between(dir_in, dir_out)
        }
      end

      # Rough module estimate for the UI stats card (no geometry touched).
      def estimate_modules(length, module_length, mode)
        return 0 if module_length < 0.01

        n = mode == 'distribute' ? (length / module_length).round : (length / module_length).ceil
        n = n.clamp(1, 99_999)
        n
      end
    end
  end
end
