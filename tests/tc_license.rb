# frozen_string_literal: true
require_relative 'support/testkit'
require 'base64'
require 'json'
require 'openssl'
require 'date'

require_relative '../railforge/core/license'

L = RailForge::Core::Licenses
TODAY = Date.parse('2026-11-05')

def make_key(email, hwid: nil, expires: nil, type: 'yearly', user: 'Client A')
  payload = { user: user, email: email, type: type }
  payload['hwid'] = hwid if hwid
  payload['expires'] = expires if expires
  b64 = Base64.strict_encode64(JSON.generate(payload))
  sig = OpenSSL::HMAC.hexdigest(OpenSSL::Digest.new('sha256'), L::SECRET_KEY, b64)
  "#{b64}.#{sig}"
end

TestKit.test('valid key validates') do
  key = make_key('client@x.com', expires: '2026-12-31')
  res = L.validate(key, 'client@x.com', local_hwid: 'HWID1', stored_hwid: '', today: TODAY)
  TestKit.assert_equal(true, res[:valid])
  TestKit.assert_equal('yearly', res[:type])
  TestKit.assert_equal('2026-12-31', res[:expires])
end

TestKit.test('permanent key (no expiry) validates') do
  key = make_key('client@x.com', type: 'permanent')
  res = L.validate(key, 'CLIENT@X.COM', local_hwid: 'HWID1', stored_hwid: '', today: TODAY)
  TestKit.assert_equal(true, res[:valid])
  TestKit.assert_equal('Permanent', res[:expires])
end

TestKit.test('email must match (case-insensitive)') do
  key = make_key('client@x.com')
  res = L.validate(key, 'other@x.com', local_hwid: 'HWID1', stored_hwid: '', today: TODAY)
  TestKit.assert_equal(false, res[:valid])
  TestKit.assert_match(/Email mismatch/, res[:message])
end

TestKit.test('uppercase/lowercase email still matches') do
  key = make_key('Client@X.com')
  res = L.validate(key, 'client@x.com', local_hwid: 'HWID1', stored_hwid: '', today: TODAY)
  TestKit.assert_equal(true, res[:valid])
end

TestKit.test('tampered signature rejected') do
  key = make_key('client@x.com')
  bad = key[0..-2] + (key[-1] == 'f' ? '0' : 'f')
  res = L.validate(bad, 'client@x.com', local_hwid: 'HWID1', stored_hwid: '', today: TODAY)
  TestKit.assert_equal(false, res[:valid])
  TestKit.assert_match(/signature mismatch/, res[:message])
end

TestKit.test('bad format rejected') do
  TestKit.assert_equal(false, L.validate('nosig', 'a@b', local_hwid: 'h', stored_hwid: '', today: TODAY)[:valid])
  TestKit.assert_equal(false, L.validate('', 'a@b', local_hwid: 'h', stored_hwid: '', today: TODAY)[:valid])
  TestKit.assert_equal(false, L.validate('a.b.c', 'a@b', local_hwid: 'h', stored_hwid: '', today: TODAY)[:valid])
end

TestKit.test('missing email rejected') do
  key = make_key('a@b.com')
  res = L.validate(key, '', local_hwid: 'h', stored_hwid: '', today: TODAY)
  TestKit.assert_equal(false, res[:valid])
end

TestKit.test('node-locked payload hwid must match local') do
  key = make_key('a@b.com', hwid: 'TARGETHW')
  res = L.validate(key, 'a@b.com', local_hwid: 'OTHERHW', stored_hwid: '', today: TODAY)
  TestKit.assert_equal(false, res[:valid])
  TestKit.assert_match(/node-locked/, res[:message])

  res = L.validate(key, 'a@b.com', local_hwid: 'targethw', stored_hwid: '', today: TODAY)
  TestKit.assert_equal(true, res[:valid])
end

TestKit.test('self-bind stored hwid must match local') do
  key = make_key('a@b.com')
  res = L.validate(key, 'a@b.com', local_hwid: 'MINE', stored_hwid: 'SOMEONEELSE', today: TODAY)
  TestKit.assert_equal(false, res[:valid])
  TestKit.assert_match(/bound to another PC/, res[:message])

  res = L.validate(key, 'a@b.com', local_hwid: 'mine', stored_hwid: 'MINE', today: TODAY)
  TestKit.assert_equal(true, res[:valid])
end

TestKit.test('expired license rejected with date message') do
  key = make_key('a@b.com', expires: '2026-11-04')
  res = L.validate(key, 'a@b.com', local_hwid: 'H', stored_hwid: '', today: TODAY)
  TestKit.assert_equal(false, res[:valid])
  TestKit.assert_match(/expired on 2026-11-04/, res[:message])
end

TestKit.test('expiry exactly today is still valid') do
  key = make_key('a@b.com', expires: '2026-11-05')
  res = L.validate(key, 'a@b.com', local_hwid: 'H', stored_hwid: '', today: TODAY)
  TestKit.assert_equal(true, res[:valid])
end

TestKit.test('garbage expiry rejected') do
  key = make_key('a@b.com', expires: 'not-a-date')
  res = L.validate(key, 'a@b.com', local_hwid: 'H', stored_hwid: '', today: TODAY)
  TestKit.assert_equal(false, res[:valid])
end

TestKit.test('signature scheme matches the offline HTML generator') do
  # The independent browser generator signs: b64(json) + HMAC-SHA256 hex.
  # Deterministically reproduce one and check our validator accepts it.
  payload_json = JSON.generate({ user: 'Ayush', email: 'a@b.com', type: 'trial' })
  payload_b64 = Base64.strict_encode64(payload_json)
  sig = OpenSSL::HMAC.hexdigest(OpenSSL::Digest.new('sha256'), L::SECRET_KEY, payload_b64)
  res = L.validate("#{payload_b64}.#{sig}", 'a@b.com', local_hwid: 'H', stored_hwid: '', today: TODAY)
  TestKit.assert_equal(true, res[:valid])
end

exit(TestKit.run_all ? 0 : 1) if $PROGRAM_NAME == __FILE__
