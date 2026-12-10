# frozen_string_literal: true
# RailForge Pro -- Exact unit conversion for both imperial and metric.
#
# All parsing converges on INCHES (SketchUp's internal unit) with double
# precision, so every imperial/metric value is scale-exact:
#   1 in = 25.4 mm (exact, international yard & pound agreement)
#   1 m  = 39.37007874015748... in (1/0.0254)
#
# Supported input styles (explicit suffix always wins over the unit
# dropdown, so users can mix freely):
#   "900"      -> value in the selected unit
#   "3'-6 1/2\""  -> feet + fractional inches
#   "3'6"      -> feet + inches (no dash)
#   "6'"       -> decimal/plain feet
#   "5.5 '"    -> decimal feet
#   "11 3/4\""   -> inches with fraction (mixed number ok)
#   "0.5m" / "25mm" / "90cm" / "3.28ft" / "14in" -> explicit metric/imperial

module RailForge
  module Core
    module Units
      MM_PER_IN = 25.4
      CM_PER_IN = 25.4 / 10.0
      IN_PER_M  = 1.0 / 0.0254
      IN_PER_MM = 1.0 / MM_PER_IN
      IN_PER_CM = 1.0 / CM_PER_IN
      IN_PER_FT = 12.0

      # Ordered list for the UI dropdown ("auto" resolves to the model).
      UNIT_KEYS = %w[auto mm cm m in ft ftin].freeze

      LABELS = {
        'mm' => 'mm', 'cm' => 'cm', 'm' => 'm',
        'in' => 'in', 'ft' => 'ft', 'ftin' => 'ft-in',
        'auto' => 'auto'
      }.freeze

      module_function

      # ---- Parsing -------------------------------------------------------

      # Parse +value+ (String) interpreted in +unit+ ("mm","cm","m","in",
      # "ft","ftin") into inches. An explicit suffix inside +value+
      # overrides +unit+. Returns Float inches or nil when unparseable.
      def parse_to_inches(value, unit)
        return nil if value.nil?

        str = value.to_s.strip.gsub('’', "'").gsub('”', '"').gsub('″', '"')
        return nil if str.empty?

        #explicit unit word suffixes (metric + imperial)
        if (m = str.match(/\A(-?[\d.,]+)\s*(mm|millimet(?:er|re))\z/i))
          return float_embrace(m[1]) * IN_PER_MM
        end
        if (m = str.match(/\A(-?[\d.,]+)\s*(cm|centimet(?:er|re))\z/i))
          return float_embrace(m[1]) * IN_PER_CM
        end
        if (m = str.match(/\A(-?[\d.,]+)\s*(m|met(?:er|re))\z/i))
          return float_embrace(m[1]) * IN_PER_M
        end
        if (m = str.match(/\A(-?[\d.,]+)\s*(ft|feet|foot)\z/i))
          return float_embrace(m[1]) * IN_PER_FT
        end
        if (m = str.match(/\A(-?[\d.,]+)\s*(in|inch(?:es)?)\z/i))
          return float_embrace(m[1])
        end

        # feet+inches forms:  3'-6 1/2", 3'6", 3'-6", 3' 6 1/2 "
        if (m = str.match(/\A(-?[\d.,]+)\s*'\s*-?\s*([\d .,\/"]+)\z/))
          feet = float_embrace(m[1])
          inches = fractional_number(m[2].gsub('"', ''))
          return nil if feet.nil? || inches.nil?

          return feet * IN_PER_FT + inches
        end

        # bare feet: 6' or 5.5'
        if (m = str.match(/\A(-?[\d.,]+)\s*'\z/))
          feet = float_embrace(m[1])
          return nil if feet.nil?

          return feet * IN_PER_FT
        end

        # Bare number (optionally fractional / with "), interpreted in the
        # dropdown unit. Plain number in ftin means feet.
        num = fractional_number(str.sub(/\A\s*(.*?)\s*["']?\z/, '\1'))
        return nil if num.nil?

        case unit
        when 'mm'  then num * IN_PER_MM
        when 'cm'  then num * IN_PER_CM
        when 'm'   then num * IN_PER_M
        when 'ft'  then num * IN_PER_FT
        else num # inches (default, auto, ftin bare number, unknown)
        end
      end

      # "11 3/4" -> 11.75 ; "3/8" -> 0.375 ; "6" -> 6.0 ; "6.5" -> 6.5
      # Commas are treated as decimal separators when unambiguous.
      def fractional_number(str)
        str = str.to_s.strip.gsub('"', '')
        return nil if str.empty?

        str = str.tr(',', '.') if !str.match(/,\d{3}/) && str.match(/[\d],\d{1,2}\z/)
        if (m = str.match(/\A(-?)\s*(\d+(?:\.\d+)?)?\s*(\d+)\s*\/\s*(\d+)\z/))
          whole = m[2] ? m[2].to_f : 0.0
          denom = m[4].to_f
          return nil if denom == 0.0

          n = whole + m[3].to_f / denom
          return m[1] == '-' ? -n : n
        end
        return nil unless str.match(/\A\s*-?\d+(?:\.\d+)?\s*\z/)

        str.to_f
      end

      # "3.5" (reads true) / "3,5" -> f3.5; invalid -> nil
      def float_embrace(str)
        s = str.to_s.strip
        return nil if s.empty?

        s = s.tr(',', '.') if s.match(/\A-?\d+,\d+\z/)
        return nil unless s.match(/\A-?\d+(?:\.\d+)?\z/)

        s.to_f
      end

      # Maps SketchUp's UnitsOptions values to our unit key.
      # LengthFormat is the *display format*, not the unit. For anything
      # other than Decimal, SketchUp's LengthUnit value is unreliable
      # (API issue #723), so infer the natural unit from the format.
      #   0 Decimal, 1 Architectural, 2 Engineering, 3 Fractional
      # LengthUnit: 0 Inches, 1 Feet, 2 Millimeters, 3 Centimeters, 4 Meters
      def model_unit(format, length_unit)
        case format.to_i
        when 0
          case length_unit.to_i
          when 1 then 'ft'
          when 2 then 'mm'
          when 3 then 'cm'
          when 4 then 'm'
          else 'in'
          end
        when 1 then 'ftin'
        when 2 then 'ft'
        when 3 then 'in'
        else 'mm'
        end
      end

      # ---- Formatting (stats display) ------------------------------------

      # Format +inches+ for display in +unit+. Returns a short string.
      def format_inches(inches, unit)
        v = inches.to_f
        case unit
        when 'mm'  then "#{trim_num(v * MM_PER_IN, 2)} mm"
        when 'cm'  then "#{trim_num(v * CM_PER_IN, 2)} cm"
        when 'm'   then "#{trim_num(v / IN_PER_M, 3)} m"
        when 'ft'  then "#{trim_num(v / IN_PER_FT, 3)} ft"
        when 'ftin' then format_feet_inches(v)
        else "#{trim_num(v, 2)} in"
        end
      end

      # 42.5 -> "3'-6 1/2\"" (nearest 1/16 inch); 72 -> "6'-0\""
      def format_feet_inches(total_inches)
        neg = total_inches < 0
        v = total_inches.abs
        feet = (v / 12.0).floor
        rem = v - feet * 12.0                    # remaining inches 0..12
        sixteenths = (rem * 16.0).round          # in 1/16-inch units
        if sixteenths >= 192                     # carried past a whole foot
          feet += 1
          sixteenths -= 192
        end
        sign = neg ? '-' : ''
        whole = sixteenths / 16
        frac_num = sixteenths % 16
        rem_txt =
          if frac_num == 0
            whole.to_s
          else
            base = whole == 0 ? '' : "#{whole} "
            "#{base}#{reduce_fraction(frac_num, 16)}"
          end
        "#{sign}#{feet}'-#{rem_txt}\""
      end

      def reduce_fraction(num, den)
        n, d = num, den
        until d.zero?
          n, d = d, n % d
        end
        g = n.zero? ? 1 : n
        "#{num / g}/#{den / g}"
      end

      def trim_num(x, dp)
        s = x.round(dp).to_s
        # ensure a digit before a possible leading ".x"
        s = s.start_with?('.') ? "0#{s}" : s
        s
      end
    end
  end
end
