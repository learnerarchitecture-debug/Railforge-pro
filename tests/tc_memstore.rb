# frozen_string_literal: true
require_relative 'support/testkit'
require_relative '../railforge/core/memstore'

class HashStorage
  attr_reader :store

  def initialize(overrides = {})
    @store = {}
    overrides.each { |k, v| @store[k] = v }
  end

  def read(name)
    @store[name]
  end

  def write(name, value)
    @store[name] = value
  end

  def corrupt!(name)
    @store[name] = 'A' * 40 # random-looking garbage blobs
  end
end

def new_mem(storage, seed = 'seed')
  RailForge::Core::MemStore.new(storage, seed)
end

M = RailForge::Core::MemStore

TestKit.test('license set/clear persists across instances') do
  st = HashStorage.new
  m1 = new_mem(st)
  m1.set_license!('client@x.com', 'KEY.DATA', 'HWID123', '2026-01-01')
  m2 = new_mem(st)
  lic = m2.license
  TestKit.assert_equal('client@x.com', lic['email'])
  TestKit.assert_equal('HWID123', lic['hwid'])
  m2.clear_license!
  m3 = new_mem(st)
  TestKit.assert_nil(m3.license)
end

TestKit.test('last settings + presets + recents roundtrip') do
  st = HashStorage.new
  m1 = new_mem(st)
  m1.set_last_settings!({ 'unit' => 'mm', 'heightRaw' => '900' })

  ok, = m1.save_preset!('Grill rail', { 'heightRaw' => '900', 'unit' => 'mm' })
  TestKit.assert_equal(true, ok)
  m1.add_recent!('C:/comps/rail.skp')
  m1.add_recent!('C:/comps/fence.skp')
  m1.add_recent!('C:/comps/rail.skp') # dedupe moves to front

  m2 = new_mem(st)
  TestKit.assert_equal({ 'unit' => 'mm', 'heightRaw' => '900' }, m2.last_settings)
  TestKit.assert_equal(1, m2.presets.length)
  TestKit.assert_equal(['C:/comps/rail.skp', 'C:/comps/fence.skp'], m2.recents)
end

TestKit.test('preset validation') do
  m = new_mem(HashStorage.new)
  ok, msg = m.save_preset!('   ', {})
  TestKit.assert_equal(false, ok)
  TestKit.assert(msg.to_s.length.positive?)
  ok, = m.save_preset!('x' * 41, {})
  TestKit.assert_equal(false, ok)
end

TestKit.test('saving a preset on a fresh store works (no frozen defaults)') do
  m = new_mem(HashStorage.new)
  ok, = m.save_preset!('First', { 'unit' => 'mm' })
  TestKit.assert_equal(true, ok)
  TestKit.assert_equal({ 'unit' => 'mm' }, m.presets['First'])
end

TestKit.test('preset delete only removes the named one') do
  m = new_mem(HashStorage.new)
  m.save_preset!('A', { 'a' => 1 })
  m.save_preset!('B', { 'b' => 2 })
  m.delete_preset!('A')
  TestKit.assert_equal('B', m.presets.keys.first)
end

TestKit.test('recents cap and clear') do
  m = new_mem(HashStorage.new)
  10.times { |i| m.add_recent!("p#{i}.skp") }
  TestKit.assert_equal(8, m.recents.length)
  TestKit.assert_equal('p9.skp', m.recents.first)
  m.clear_recents!
  TestKit.assert_equal([], m.recents)
end

TestKit.test('updater config persistence') do
  st = HashStorage.new
  m1 = new_mem(st)
  m1.set_updater_config!('repo' => 'archinsights/railforge', 'auto' => false)
  m2 = new_mem(st)
  TestKit.assert_equal('archinsights/railforge', m2.updater_repo)
  TestKit.assert_equal(false, m2.updater_auto?)
end

TestKit.test('corrupted blobs fall back to defaults (no crash)') do
  st = HashStorage.new
  st.corrupt!('mem')
  st.corrupt!('license')
  m = new_mem(st)
  TestKit.assert_equal({}, m.last_settings)
  TestKit.assert_equal([], m.recents)
  TestKit.assert_nil(m.license)
end

TestKit.test('different machine seed cannot read memory') do
  st = HashStorage.new
  m1 = new_mem(st, 'machine-A')
  m1.set_last_settings!({ 'unit' => 'ft' })
  m2 = new_mem(st, 'machine-B')
  TestKit.assert_equal({}, m2.last_settings)
end

TestKit.test('ui pref merges and persists') do
  st = HashStorage.new
  m = new_mem(st)
  m.set_ui_pref!('tab' => 'account')
  m2 = new_mem(st)
  TestKit.assert_equal('account', m2.ui_pref['tab'])
end

exit(TestKit.run_all ? 0 : 1) if $PROGRAM_NAME == __FILE__
