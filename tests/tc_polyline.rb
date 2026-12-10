# frozen_string_literal: true
require_relative 'support/testkit'
require_relative '../railforge/core/polyline'

PL = RailForge::Core::Polyline
V3 = RailForge::Core::V3

TestKit.test('straight path: length, sampling, tangent') do
  pl = PL.new([[0, 0, 0], [12, 0, 0]])
  TestKit.assert_in_delta(12.0, pl.length, 1.0e-9)
  pt, tan = pl.sample_at(6.0)
  TestKit.assert_in_delta(6.0, pt[0], 1.0e-9)
  TestKit.assert_in_delta(0.0, pt[1], 1.0e-9)
  TestKit.assert_in_delta(1.0, tan[0], 1.0e-9)
end

TestKit.test('clamping beyond the ends') do
  pl = PL.new([[0, 0, 0], [10, 0, 0]])
  pt, _ = pl.sample_at(-5)
  TestKit.assert_equal([0.0, 0.0, 0.0], pt)
  pt, _ = pl.sample_at(400)
  TestKit.assert_equal([10.0, 0.0, 0.0], pt)
end

TestKit.test('smooth tangent at interior vertex acts as bisector') do
  pl = PL.new([[0, 0, 0], [4, 0, 0], [4, 3, 0]], smooth: true)
  _, tan_mid = pl.sample_at(4.0)
  TestKit.assert_in_delta(Math.sqrt(0.5), tan_mid[0], 1.0e-9)
  TestKit.assert_in_delta(Math.sqrt(0.5), tan_mid[1], 1.0e-9)
end

TestKit.test('non-smooth mode keeps raw segment directions') do
  pl = PL.new([[0, 0, 0], [4, 0, 0], [4, 3, 0]], smooth: false)
  _, tan = pl.sample_at(4.0)
  TestKit.assert_in_delta(0.0, tan[0], 1.0e-9)
  TestKit.assert_in_delta(1.0, tan[1], 1.0e-9) # starts second segment
end

TestKit.test('sampling interpolation across segments') do
  pl = PL.new([[0, 0, 0], [4, 0, 0], [4, 3, 0]])
  pt, _ = pl.sample_at(6.0) # 6 total: 4 on seg1 + 2 into seg2 (len 3)
  TestKit.assert_equal([4.0, 2.0, 0.0], pt)
  TestKit.assert_in_delta(7.0, pl.length, 1.0e-9)
  pt2, _ = pl.sample_at(4.5)
  TestKit.assert_equal([4.0, 0.5, 0.0], pt2)
end

TestKit.test('sampling is correct when distances arrive out of order') do
  pl = PL.new([[0, 0, 0], [10, 0, 0], [20, 0, 0]])
  far, _ = pl.sample_at(15.0)
  TestKit.assert_equal([15.0, 0.0, 0.0], far)
  near, _ = pl.sample_at(5.0) # must not reuse the segment-2 cursor
  TestKit.assert_equal([5.0, 0.0, 0.0], near)
  mid, _ = pl.sample_at(10.0)
  TestKit.assert_equal([10.0, 0.0, 0.0], mid)
end

TestKit.test('duplicate consecutive points collapse') do
  pl = PL.new([[0, 0, 0], [0, 0, 0], [10, 0, 0]])
  TestKit.assert_in_delta(10.0, pl.length, 1.0e-9)
  TestKit.assert_equal(2, pl.points.length)
end

TestKit.test('closed loop keeps full perimeter') do
  pts = [[0, 0, 0], [4, 0, 0], [4, 4, 0], [0, 4, 0], [0, 0, 0]]
  pl = PL.new(pts)
  TestKit.assert_in_delta(16.0, pl.length, 1.0e-9)
end

TestKit.test('tangent field stays unit length everywhere') do
  pts = []
  12.times { |i| pts.push([Math.cos(i / 12.0 * 2 * Math::PI) * 50, Math.sin(i / 12.0 * 2 * Math::PI) * 50, 0]) }
  pts.push(pts.first.dup) # close it
  pl = PL.new(pts)
  (0...(pl.length * 2).round).each do |i|
    _, tan = pl.sample_at(i * 0.5)
    TestKit.assert_in_delta(1.0, V3.len(tan), 1.0e-9, "tangent at d=#{i * 0.5}")
  end
end

TestKit.test('degenerate two-duplicate input is empty-safe') do
  pl = PL.new([[0, 0, 0]])
  TestKit.assert_equal(true, pl.empty?)
  TestKit.assert_in_delta(0.0, pl.length, 1.0e-9)
end

exit(TestKit.run_all ? 0 : 1) if $PROGRAM_NAME == __FILE__
