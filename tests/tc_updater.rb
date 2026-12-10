# frozen_string_literal: true
require_relative 'support/testkit'
require 'socket'
require 'tmpdir'
require 'fileutils'

# Updater needs RailForge::VERSION (normally defined by railforge.rb).
module RailForge
  VERSION = '2.0.1'
end

require_relative '../railforge/plugin/updater'

U = RailForge::Plugin::Updater

TestKit.test('semver: compares patch/minor/major') do
  TestKit.assert_equal([2, 0, 1, 0], U.semver('2.0.1'))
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
  TestKit.assert_equal(RailForge::VERSION, snap['installed_version'])
end

TestKit.test('latest_url keeps the owner/repo path separator literal') do
  upd = U.new
  TestKit.assert_equal('https://api.github.com/repos/acme/railforge/releases/latest',
                       upd.latest_url('acme/railforge'))
end

TestKit.test('http_download follows redirects and streams the final file') do
  server = TCPServer.new('127.0.0.1', 0)
  port = server.addr[1]
  body = 'RBZ-PAYLOAD'
  thread = Thread.new do
    begin
      2.times do |i|
        client = server.accept
        while (line = client.gets)
          break if line.strip.empty?
        end
        if i.zero?
          client.write("HTTP/1.1 302 Found\r\n" \
                       "Location: /final.rbz\r\nContent-Length: 0\r\nConnection: close\r\n\r\n")
        else
          client.write("HTTP/1.1 200 OK\r\n" \
                       "Content-Length: #{body.bytesize}\r\nConnection: close\r\n\r\n#{body}")
        end
        client.close
      end
    ensure
      server.close rescue nil
    end
  end

  dir = Dir.mktmpdir('railforge-test')
  dest = File.join(dir, 'update.rbz')
  saved_proxy = %w[HTTP_PROXY http_proxy HTTPS_PROXY https_proxy NO_PROXY no_proxy]
                .map { |k| [k, ENV[k]] }
  begin
    %w[HTTP_PROXY http_proxy HTTPS_PROXY https_proxy].each { |k| ENV.delete(k) }
    ENV['NO_PROXY'] = '127.0.0.1'
    ENV['no_proxy'] = '127.0.0.1'
    size = U.new.http_download("http://127.0.0.1:#{port}/start", dest)
    TestKit.assert_equal(body.bytesize, size)
    TestKit.assert_equal(body, File.binread(dest))
  ensure
    saved_proxy.each { |k, v| v.nil? ? ENV.delete(k) : ENV[k] = v }
    thread.join(5)
    FileUtils.remove_entry(dir) if File.directory?(dir)
  end
end

TestKit.test('repo sanitization accepts github URLs and .git suffixes') do
  upd = U.new
  TestKit.assert_equal('acme/railforge', upd.sanitize_repo('https://github.com/acme/railforge.git'))
  TestKit.assert_equal('acme/railforge', upd.sanitize_repo(' acme/railforge '))
  TestKit.assert_equal('acme/railforge', upd.sanitize_repo('acme/railforge/'))
end

TestKit.test('start_check_and_download is safe while a worker is already running') do
  upd = U.new
  gate = Queue.new
  fake = Thread.new { gate.pop }
  begin
    upd.instance_variable_set(:@thread, fake)
    # Old code called snapshot while holding @mutex -> ThreadError here.
    snap = upd.start_check_and_download('acme/railforge', Dir.tmpdir)
    TestKit.assert_equal('idle', snap['state'])
  ensure
    gate << true
    fake.join(2)
  end
end

TestKit.test('check_now rejects a malformed repo without touching the network') do
  snap = U.new.check_now('not a repo')
  TestKit.assert_equal('error', snap['state'])
  TestKit.assert(snap['message'].downcase.include?('repository'))
end

TestKit.test('auto-install uses install_from_archive and tolerates old arity') do
  calls = []
  fake = Module.new
  fake.define_singleton_method(:install_from_archive) { |*args| calls << args; true }
  Object.const_set(:Sketchup, fake)
  begin
    result = U.new.install_archive('C:/tmp/railforge.rbz')
    TestKit.assert_equal(true, result)
    TestKit.assert_equal([['C:/tmp/railforge.rbz', false]], calls)

    legacy = Module.new
    legacy_calls = []
    legacy.define_singleton_method(:install_from_archive) { |path| legacy_calls << path; true }
    Object.send(:remove_const, :Sketchup)
    Object.const_set(:Sketchup, legacy)
    result = U.new.install_archive('C:/tmp/legacy.rbz')
    TestKit.assert_equal(true, result)
    TestKit.assert_equal(['C:/tmp/legacy.rbz'], legacy_calls)

    Object.send(:remove_const, :Sketchup)
    missing = U.new.install_now
    TestKit.assert_equal(false, missing[:ok])
  ensure
    Object.send(:remove_const, :Sketchup) if defined?(Sketchup)
  end
end

exit(TestKit.run_all ? 0 : 1) if $PROGRAM_NAME == __FILE__
