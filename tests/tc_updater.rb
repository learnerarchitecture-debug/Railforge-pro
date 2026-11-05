# frozen_string_literal: true
require_relative 'support/testkit'

# Updater needs RailForge::VERSION (normally defined by railforge.rb).
module RailForge
  VERSION = '2.0.0'
end

require_relative '../railforge/plugin/updater'

U = RailForge::Plugin::Updater

TestKit.test('semver: compares patch/minor/major') do
  TestKit.assert_equal([2, 0, 0, 0], U.semver('2.0.0'))
  TestKit.assert_equal([3, 1, 0, 0], U.semver('v3.1'))
  TestKit.assert_equal([2, 0, 13, 5], U.semver('2.0.13.5'))
  TestKit.assert_equal([0, 0, 0, 0], U.semver('abc'))
end

TestKit.test('parse_release_json: picks largest rbz asset') do
  payload = {
    'tag_name' => 'v2.1.4',
    'name' => 'RailForge Pro 2.1.4',
    'html_url' => 'https://github.com/acme/railforge/releases/tag/v2.1.4',
    'assets' => [
      { 'name' => 'railforge.rbz', 'size' => 3_000, 'browser_download_url' => 'https://x/railforge.rbz' },
      { 'name' => 'railforge-big.rbz', 'size' => 9_000, 'browser_download_url' => 'https://x/big.rbz' },
      { 'name' => 'readme.txt', 'size' => 10_000, 'browser_download_url' => 'https://x/readme.txt' }
    ]
  }
  info = U.parse_release_json(payload)
  TestKit.assert_equal('2.1.4', info[:version])
  TestKit.assert_equal('https://x/big.rbz', info[:asset_url])
  TestKit.assert_equal('railforge-big.rbz', info[:asset_name])
  TestKit.assert(info[:asset_size] == 9_000)
end

TestKit.test('parse_release_json: no rbz asset -> helpful message') do
  payload = {
    'tag_name' => 'v2.1.4',
    'assets' => [{ 'name' => 'readme.txt', 'size' => 1, 'browser_download_url' => 'https://x/r.txt' }]
  }
  msg = U.parse_release_json(payload)
  TestKit.assert(msg.to_s.include?('no .rbz asset'))
end

TestKit.test('parse_release_json: no release -> helpful message') do
  msg = U.parse_release_json({ 'message' => 'Not Found' })
  TestKit.assert(msg.to_s.include?('release'))
end

TestKit.test('snapshot shape is JSON-safe and complete') do
  upd = U.new
  snap = upd.snapshot
  %w[state message pct bytes_received bytes_total repo downloaded installed_version latest].each do |k|
    TestKit.assert(snap.key?(k), "missing key #{k}")
  end
  TestKit.assert_equal('idle', snap['state'])
  TestKit.assert_equal('2.0.0', snap['installed_version'])
end

TestKit.test('repo sanitization accepts github URLs and .git suffixes') do
  upd = U.new
  TestKit.assert_equal('acme/railforge', upd.sanitize_repo('https://github.com/acme/railforge.git'))
  TestKit.assert_equal('acme/railforge', upd.sanitize_repo(' acme/railforge '))
end

TestKit.test('check_now with empty repo fails fast with clear message') do
  upd = U.new
  snap = upd.check_now('')
  TestKit.assert_equal('error', snap['state'])
  TestKit.assert(snap['message'].include?('repository'))
end

exit(TestKit.run_all ? 0 : 1) if $PROGRAM_NAME == __FILE__
