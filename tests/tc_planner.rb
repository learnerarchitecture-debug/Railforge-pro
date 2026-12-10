# frozen_string_literal: true
require_relative 'support/testkit'
require_relative '../railforge/core/planner'

P = RailForge::Core::Planner

def pt(x, y, z = 0.0)
  [x.to_f, y.to_f, z.to_f]
end

TestKit.test('chain: simple 3-edge line becomes one 4-point path') do
  pairs = [
    [pt(0, 0), pt(4, 0)],
    [pt(4, 0), pt(8, 0)],
    [pt(8, 0), pt(12, 0)]
  ]
  paths = P.chain_paths(pairs)
  TestKit.assert_equal(1, paths.length)
  TestKit.assert_equal(4, paths[0].length)
  TestKit.assert_equal(pt(0, 0), paths[0].first)
  TestKit.assert_equal(pt(12, 0), paths[0].last)
end

TestKit.test('chain: edge orientation does not matter') do
  pairs = [
    [pt(4, 0), pt(0, 0)],
    [pt(8, 0), pt(12, 0)],
    [pt(4, 0), pt(8, 0)]
  ]
  paths = P.chain_paths(pairs)
  TestKit.assert_equal(1, paths.length)
  TestKit.assert_equal(pt(0, 0), paths[0].first)
  TestKit.assert_equal(pt(12, 0), paths[0].last)
end

TestKit.test('chain: closed square loop returns to start') do
  a, b, c, d = pt(0, 0), pt(6, 0), pt(6, 6), pt(0, 6)
  pairs = [[a, b], [b, c], [c, d], [d, a]]
  paths = P.chain_paths(pairs)
  TestKit.assert_equal(1, paths.length)
  TestKit.assert_equal(5, paths[0].length)
  TestKit.assert_in_delta(0.0, RailForge::Core::V3.dist(paths[0].first, paths[0].last), 1.0e-9)
end

TestKit.test('chain: T junction splits into two paths, straight flows first') do
  # A--B--C straight with a branch B--E at 90 deg
  a, b, c, e = pt(0, 0), pt(4, 0), pt(8, 0), pt(4, 4)
  pairs = [[a, b], [b, c], [b, e]]
  paths = P.chain_paths(pairs)
  TestKit.assert_equal(2, paths.length)
  straight = paths.find { |p| p.length == 3 && RailForge::Core::V3.dist(p.first, a) < 1.0e-6 }
  TestKit.assert(straight, 'A-B-C straight chain expected')
  branch = paths.find { |p| p.length == 2 }
  TestKit.assert(branch, 'B-E branch expected')
end

TestKit.test('chain: zero-length edges are skipped') do
  pairs = [[pt(0, 0), pt(4, 0)], [pt(4, 0), pt(4, 0)], [pt(4, 0), pt(8, 0)]]
  paths = P.chain_paths(pairs)
  TestKit.assert_equal(1, paths.length)
  TestKit.assert_equal(3, paths[0].length)
end

TestKit.test('split_runs: gentle curve stays as one run') do
  pts = [pt(0, 0), pt(10, 0), pt(20, 1.2)] # ~7 deg turn
  runs = P.split_runs(pts, 0.52)
  TestKit.assert_equal(1, runs.length)
  TestKit.assert_equal(3, runs[0].length)
end

TestKit.test('split_runs: sharp corner breaks the run') do
  pts = [pt(0, 0), pt(10, 0), pt(10, 10)] # 90 deg
  runs = P.split_runs(pts, 0.52)
  TestKit.assert_equal(2, runs.length)
end

TestKit.test('build_steps trim mode') do
  steps = P.build_steps(100.0, 30.0, 'trim', 1.0)
  lens = steps.map { |s| s[:end_dist] - s[:start_dist] }
  TestKit.assert_in_delta([30.0, 30.0, 30.0, 10.0].sum, lens.sum, 1.0e-9)
  TestKit.assert_in_delta(10.0, lens.last, 1.0e-9)
  TestKit.assert_equal(true, steps.last[:is_last_trim])
  TestKit.assert_equal(1.0, steps.last[:x_scale])
  TestKit.assert_equal([false, false, false, true], steps.map { |s| s[:is_last_trim] })
end

TestKit.test('build_steps distribute mode spans full length') do
  steps = P.build_steps(100.0, 30.0, 'distribute', 1.0)
  TestKit.assert_equal(3, steps.length)
  TestKit.assert_in_delta(100.0, steps.last[:end_dist], 1.0e-9)
  TestKit.assert_in_delta(100.0 / 30.0 / 3, steps[0][:x_scale], 1.0e-9)
end

TestKit.test('build_steps handles flip ends gracefully') do
  TestKit.assert_equal([], P.build_steps(0.0, 30.0, 'trim', 1.0))
  TestKit.assert_equal(1, P.build_steps(1.0, 30.0, 'trim', 1.0).length)
end

TestKit.test('slice_positions basic + cap') do
  TestKit.assert_equal([6.0, 12.0, 18.0], P.slice_positions(20.0, 6.0))
  capped = P.slice_positions(1_000_000.0, 1.0)
  TestKit.assert_equal(2000, capped.length)
  TestKit.assert_equal(true, capped.each_cons(2).all? { |a, b| b > a })
end

TestKit.test('corners_between computes bisector miter') do
  runs = [[pt(0, 0), pt(10, 0)], [pt(10, 0), pt(10, 10)]]
  corners = P.corners_between(runs)
  TestKit.assert_equal(1, corners.length)
  c = corners[0]
  TestKit.assert_in_delta(Math::PI / 2, c[:angle], 1.0e-9)
  TestKit.assert_in_delta(Math.sqrt(0.5), c[:miter][0], 1.0e-9)
  TestKit.assert_in_delta(Math.sqrt(0.5), c[:miter][1], 1.0e-9)
end

TestKit.test('corners_between ignores disconnected runs') do
  runs = [[pt(0, 0), pt(10, 0)], [pt(50, 0), pt(50, 10)]]
  TestKit.assert_equal(0, P.corners_between(runs).length)
end

TestKit.test('corners_between welds a closed loop back to the first run') do
  runs = [
    [pt(0, 0), pt(10, 0)],
    [pt(10, 0), pt(10, 10)],
    [pt(10, 10), pt(0, 10)],
    [pt(0, 10), pt(0, 0)]
  ]
  corners = P.corners_between(runs)
  TestKit.assert_equal(4, corners.length)
  closure = corners.find { |c| c[:run_idx_a] == 3 && c[:run_idx_b] == 0 }
  TestKit.assert(closure, 'loop closure corner expected')
  TestKit.assert_in_delta(Math::PI / 2, closure[:angle], 1.0e-9)
  TestKit.assert_in_delta(0.0, RailForge::Core::V3.dist(closure[:vertex], pt(0, 0)), 1.0e-9)
end

TestKit.test('estimate_modules') do
  TestKit.assert_equal(4, P.estimate_modules(100.0, 30.0, 'trim'))
  TestKit.assert_equal(3, P.estimate_modules(100.0, 30.0, 'distribute'))
  TestKit.assert_equal(0, P.estimate_modules(100.0, 0.0, 'trim'))
end

TestKit.test('a full plan: chain -> runs -> corners -> steps agrees') do
  pairs = [[pt(0, 0), pt(4, 0)], [pt(4, 0), pt(8, 0)], [pt(8, 0), pt(8, 4)]]
  paths = P.chain_paths(pairs)
  TestKit.assert_equal(1, paths.length)
  runs = P.split_runs(paths[0], 0.52) # 90 deg corner splits
  TestKit.assert_equal(2, runs.length)
  steps = runs.map { |r| P.build_steps(RailForge::Core::Polyline.new(r).length, 2.0, 'trim', 1.0) }
  modules_total = steps.sum(&:length)
  TestKit.assert_equal(6, modules_total)
end

exit(TestKit.run_all ? 0 : 1) if $PROGRAM_NAME == __FILE__
