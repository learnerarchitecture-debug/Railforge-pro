# frozen_string_literal: true
require_relative 'support/testkit'
require_relative '../railforge/core/vault'

V = RailForge::Core::Vault

TestKit.test('seal/unseal roundtrip preserves structure') do
  v = V.new('seed-abc')
  doc = {
    'str' => 'hello railforge âœ“', 'n' => 3.14159, 'l' => [1, 2, 3],
    'nest' => { 'a' => true, 'b' => nil, 'c' => { 'd' => 'deep' } },
    'empty' => {}, 'list' => []
  }
  blob = v.seal(doc)
  TestKit.assert_match(/\ARFV1\./, blob)
  TestKit.assert_equal(doc, v.unseal(blob))
end

TestKit.test('every blob is different (random IV) and self-consistent') do
  v = V.new('seed-abc')
  a = v.seal({ 'x' => 1 })
  b = v.seal({ 'x' => 1 })
  TestKit.assert(a != b)
  TestKit.assert_equal({ 'x' => 1 }, v.unseal(a))
  TestKit.assert_equal({ 'x' => 1 }, v.unseal(b))
end

TestKit.test('tampered ciphertext is rejected') do
  v = V.new('seed-abc')
  blob = v.seal({ 'x' => 1 })
  head, body, mac = blob.split('.', -1)
  # flip a char in the payload
  flip = body[0] == 'A' ? 'B' + body[1..] : 'A' + body[1..]
  TestKit.assert_nil(v.unseal("#{head}.#{flip}.#{mac}"))
end

TestKit.test('tampered mac is rejected') do
  v = V.new('seed-abc')
  blob = v.seal({ 'x' => 1 })
  head, body, mac = blob.split('.', -1)
  bad = mac[0] == 'A' ? 'B' + mac[1..] : 'A' + mac[1..]
  TestKit.assert_nil(v.unseal("#{head}.#{body}.#{bad}"))
end

TestKit.test('different seed cannot read the data') do
  v1 = V.new('seed-abc')
  v2 = V.new('seed-xyz')
  blob = v1.seal({ 'secret' => 'license' })
  TestKit.assert_nil(v2.unseal(blob))
end

TestKit.test('malformed blobs are nil, never raise') do
  v = V.new('seed')
  TestKit.assert_nil(v.unseal(nil))
  TestKit.assert_nil(v.unseal(''))
  TestKit.assert_nil(v.unseal('garbage'))
  TestKit.assert_nil(v.unseal('RFV1.aaa.bbb.ccc'))
end

exit(TestKit.run_all ? 0 : 1) if $PROGRAM_NAME == __FILE__
