# frozen_string_literal: true
require_relative 'support/testkit'
require_relative '../railforge/core/units'

U = RailForge::Core::Units

TestKit.test('metric: 900 mm -> exact inches') do
  TestKit.assert_in_delta(900.0 / 25.4, U.parse_to_inches('900', 'mm'), 1.0e-9)
end

TestKit.test('metric: 90 cm and 0.9 m are identical scale') do
  TestKit.assert_in_delta(U.parse_to_inches('90', 'cm'), U.parse_to_inches('0.9', 'm'), 1.0e-9)
  TestKit.assert_in_delta(35.4330708661, U.parse_to_inches('0.9', 'm'), 1.0e-6)
end

TestKit.test('imperial: 3\'-6" forms all parse to 42.0') do
  TestKit.assert_in_delta(42.0, U.parse_to_inches(%q(3'-6"), 'in'), 1.0e-9)
  TestKit.assert_in_delta(42.0, U.parse_to_inches(%q(3'6"), 'in'), 1.0e-9)
  TestKit.assert_in_delta(42.0, U.parse_to_inches(%q(3'-6"), 'mm'), 1.0e-9)
end

TestKit.test('imperial: fractional feet + inches') do
  TestKit.assert_in_delta(42.5, U.parse_to_inches(%q(3'-6 1/2"), 'in'), 1.0e-9)
  TestKit.assert_in_delta(42.25, U.parse_to_inches(%q(3'-6 1/4"), 'in'), 1.0e-9)
end

TestKit.test('feet: 6\' and 5.5\' ') do
  TestKit.assert_in_delta(72.0, U.parse_to_inches("6'", 'mm'), 1.0e-9)
  TestKit.assert_in_delta(66.0, U.parse_to_inches("5.5'", 'mm'), 1.0e-9)
end

TestKit.test('bare number depends on dropdown unit') do
  TestKit.assert_in_delta(36.0, U.parse_to_inches('36', 'in'), 1.0e-9)
  TestKit.assert_in_delta(36.0 / 25.4, U.parse_to_inches('36', 'mm'), 1.0e-9)
  # ft-in means notation; a bare value is inches, matching SketchUp input.
  TestKit.assert_in_delta(36.0, U.parse_to_inches('36', 'ftin'), 1.0e-9)
  TestKit.assert_in_delta(432.0, U.parse_to_inches('36', 'ft'), 1.0e-9)
end

TestKit.test('explicit suffix overrides dropdown') do
  TestKit.assert_in_delta(200.0 / 25.4, U.parse_to_inches('200mm', 'in'), 1.0e-9)
  TestKit.assert_in_delta(2.5 / 0.0254, U.parse_to_inches('2.5m', 'in'), 1.0e-9)
  TestKit.assert_in_delta(14.0, U.parse_to_inches('14in', 'in'), 1.0e-9)
  TestKit.assert_in_delta(3.28 * 12.0, U.parse_to_inches('3.28ft', 'in'), 1.0e-9)
  TestKit.assert_in_delta(90.0 / 2.54, U.parse_to_inches('90 CM', 'ft'), 1.0e-9)
end

TestKit.test('fractional inches (mixed number)') do
  TestKit.assert_in_delta(1.5, U.parse_to_inches('1 1/2', 'in'), 1.0e-9)
  TestKit.assert_in_delta(11.75, U.parse_to_inches('11 3/4"', 'in'), 1.0e-9)
  TestKit.assert_in_delta(0.375, U.parse_to_inches('3/8', 'in'), 1.0e-9)
end

TestKit.test('comma decimal input') do
  TestKit.assert_in_delta(1.5, U.parse_to_inches('1,5', 'in'), 1.0e-9)
end

TestKit.test('invalid input returns nil') do
  TestKit.assert_nil(U.parse_to_inches('abc', 'mm'))
  TestKit.assert_nil(U.parse_to_inches('', 'mm'))
  TestKit.assert_nil(U.parse_to_inches('12/0', 'in'))
  TestKit.assert_nil(U.parse_to_inches('1000ms', 'mm'))
end

TestKit.test('ftin display: nearest 1/16 with reduced fractions') do
  TestKit.assert_equal('3\'-6 1/2"', U.format_inches(42.5, 'ftin'))
  TestKit.assert_equal('6\'-0"', U.format_inches(72.0, 'ftin'))
  TestKit.assert_equal('-0\'-4 1/2"', U.format_inches(-4.5, 'ftin'))
  TestKit.assert_equal('0\'-1 1/16"', U.format_inches(1.0625, 'ftin'))
end

TestKit.test('decimal unit display') do
  TestKit.assert_equal('50.8 mm', U.format_inches(2.0, 'mm'))
  TestKit.assert_equal('0.229 m', U.format_inches(9.0, 'm'))
  TestKit.assert_equal('0.75 ft', U.format_inches(9.0, 'ft'))
  TestKit.assert_equal('9.0 in', U.format_inches(9.0, 'in'))
end

TestKit.test('model auto-unit follows LengthFormat + LengthUnit') do
  TestKit.assert_equal('in', U.model_unit(0, 0))
  TestKit.assert_equal('ft', U.model_unit(0, 1))
  TestKit.assert_equal('mm', U.model_unit(0, 2))
  TestKit.assert_equal('cm', U.model_unit(0, 3))
  TestKit.assert_equal('m', U.model_unit(0, 4))
  TestKit.assert_equal('ftin', U.model_unit(1, 0))
  TestKit.assert_equal('ft', U.model_unit(2, 0))
  TestKit.assert_equal('in', U.model_unit(3, 0))
  TestKit.assert_equal('mm', U.model_unit(99, 99))
end

TestKit.test('format/parse roundtrip stays within 1/16 in') do
  [42.33, 63.99, 90.5, 144.0, 7.87, 100.0].each do |inches|
    txt = U.format_inches(inches, 'ftin')
    back = U.parse_to_inches(txt, 'in')
    TestKit.assert_in_delta(inches, back, 1.0 / 16.0 + 1.0e-6, "roundtrip #{inches}")
  end
end

# Standalone: ruby tests/tc_units.rb
exit(TestKit.run_all ? 0 : 1) if $PROGRAM_NAME == __FILE__
