# frozen_string_literal: true
# RailForge Pro -- Core pure-Ruby 3D helpers.
# NOTE: These helpers are SketchUp-free (plain [x,y,z] arrays) so that the
# core geometry / path planning logic can be unit tested outside SketchUp
# with a plain Ruby interpreter.

module RailForge
  module Core
    # A tiny value-object 3D vector module. Points and vectors are plain
    # 3-element arrays [x, y, z] in model units (SketchUp uses inches
    # internally; all core math below is unit-agnostic).
    module V3
      module_function

      def add(a, b)
        [a[0] + b[0], a[1] + b[1], a[2] + b[2]]
      end

      def sub(a, b)
        [a[0] - b[0], a[1] - b[1], a[2] - b[2]]
      end

      def mul(a, k)
        [a[0] * k, a[1] * k, a[2] * k]
      end

      def dot(a, b)
        a[0] * b[0] + a[1] * b[1] + a[2] * b[2]
      end

      def len(a)
        Math.sqrt(dot(a, a))
      end

      def dist(a, b)
        len(sub(a, b))
      end

      # Normalize; returns the zero vector for near-zero input.
      def norm(a)
        l = len(a)
        return [0.0, 0.0, 0.0] if l < 1.0e-12

        mul(a, 1.0 / l)
      end

      # Normalize with an explicit fallback when the vector is degenerate.
      def norm_or(a, fallback)
        l = len(a)
        return fallback || [1.0, 0.0, 0.0] if l < 1.0e-12

        mul(a, 1.0 / l)
      end

      def cross(a, b)
        [
          a[1] * b[2] - a[2] * b[1],
          a[2] * b[0] - a[0] * b[2],
          a[0] * b[1] - a[1] * b[0]
        ]
      end

      # Angle in radians between two vectors (0..PI). Degenerate input -> 0.
      def angle_between(a, b)
        la = len(a)
        lb = len(b)
        return 0.0 if la < 1.0e-12 || lb < 1.0e-12

        c = dot(a, b) / (la * lb)
        c = 1.0 if c > 1.0
        c = -1.0 if c < -1.0
        Math.acos(c)
      end

      # Component-wise interpolation between two points/vectors.
      def lerp(a, b, t)
        [
          a[0] + (b[0] - a[0]) * t,
          a[1] + (b[1] - a[1]) * t,
          a[2] + (b[2] - a[2]) * t
        ]
      end
    end
  end
end
