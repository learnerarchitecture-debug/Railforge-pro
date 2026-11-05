# frozen_string_literal: true
# RailForge Pro -- Path sampling with smooth tangent frames.
#
# The polyline is consumed by the warp engine: loose rail geometry is
# rebuilt along this path, so the tangent field quality directly controls
# how smooth bends and joints look in the generated model.

require_relative 'common'

module RailForge
  module Core
    class Polyline
      # Segments shorter than this (inches) are collapsed.
      ZERO_TOL = 0.001

      attr_reader :points, :segments, :length

      # +points+ is an array of [x, y, z] triples.
      # +smooth+ blends interior vertex tangents into angle bisectors so
      # small kinks render as continuous curves instead of hard flips.
      def initialize(points, smooth: true)
        pts = points.filter_map do |p|
          next nil if p.nil?

          [p[0].to_f, p[1].to_f, p[2].to_f]
        end

        # Collapse duplicate consecutive points.
        collapsed = []
        pts.each do |p|
          next if !collapsed.empty? && V3.dist(collapsed.last, p) < ZERO_TOL

          collapsed.push(p)
        end
        @points = collapsed
        @segments = []
        @length = 0.0

        (@points.length - 1).times do |i|
          a = @points[i]
          b = @points[i + 1]
          d = V3.dist(a, b)
          next if d < ZERO_TOL

          @length += d
          @segments.push({ s: a, e: b, len: d, dir: V3.norm(V3.sub(b, a)),
                           cum_end: @length, vi: i })
        end

        @vtx_dirs = build_vertex_dirs(smooth)
        @cursor = 0
      end

      def empty?
        @segments.empty?
      end

      # Returns [point_xyz, tangent_xyz] at a distance along the path.
      # dist is clamped to [0, total_length].
      def sample_at(dist)
        return [[0.0, 0.0, 0.0], [1.0, 0.0, 0.0]] if empty?
        return [@points.first, @segments.first[:dir]] if dist <= 0.0
        return [@points.last, @segments.last[:dir]] if dist >= @length

        # Fast-forward the cursor when callers scan monotonically (warp).
        @cursor = 0 if @segments[@cursor][:cum_end] < dist
        seg = nil
        while @cursor < @segments.length
          seg = @segments[@cursor]
          break if dist <= seg[:cum_end]

          @cursor += 1
        end
        seg ||= @segments.last

        local = seg[:len] > 0.0 ? (dist - (seg[:cum_end] - seg[:len])) / seg[:len] : 0.0
        local = 0.0 if local.nan?
        local = [[local, 0.0].max, 1.0].min
        point = V3.lerp(seg[:s], seg[:e], local)
        tangent = V3.norm_or(V3.lerp(@vtx_dirs[seg[:vi]], @vtx_dirs[seg[:vi] + 1], local),
                             seg[:dir])
        [point, tangent]
      end

      private

      # One unit direction per vertex. Endpoints reuse the adjacent segment
      # direction; interior vertices use the angle bisector of the two
      # segments (guarded against ~180 degree reversals).
      def build_vertex_dirs(smooth)
        return [] if @segments.empty?

        dirs = Array.new(@segments.length + 1)
        dirs[0] = @segments[0][:dir]
        dirs[@segments.length] = @segments[-1][:dir]

        @segments.length.times do |i|
          next unless i + 1 < @segments.length

          prev_dir = @segments[i][:dir]
          next_dir = @segments[i + 1][:dir]
          dirs[i + 1] =
            if smooth
              blended = V3.norm_or(V3.add(prev_dir, next_dir), prev_dir)
              reversed = V3.dot(prev_dir, next_dir) < -0.999
              reversed ? next_dir : blended
            else
              next_dir
            end
        end
        dirs.each_with_index { |d, i| dirs[i] = [1.0, 0.0, 0.0] if d.nil? }
        dirs
      end
    end
  end
end
