# frozen_string_literal: true
# RailForge Pro -- Encrypted storage primitives.
#
# Provides AES-256-CBC authenticated encryption (encrypt-then-MAC with an
# independent HMAC-SHA256 key) for anything RailForge persists: license
# records and the memory document (last settings, presets, recent
# components, updater configuration).
#
# Key material derives from a per-machine seed (hardware ID), so a vault
# blob is worthless on any other PC and cannot be forged without the
# matching key. Format: "RFV1.<b64(iv + ciphertext)>.<b64(hmac)>".

require 'openssl'
require 'base64'
require 'json'

module RailForge
  module Core
    class Vault
      FORMAT_TAG = 'RFV1'

      def initialize(seed)
        raise ArgumentError, 'seed required' if seed.to_s.empty?

        @enc_key = OpenSSL::Digest::SHA256.digest("railforge|enc|#{seed}")
        @mac_key = OpenSSL::Digest::SHA256.digest("railforge|mac|#{seed}")
      end

      # Encrypts any JSON-serializable object. Returns the blob string.
      def seal(object)
        data = JSON.generate(object)
        cipher = OpenSSL::Cipher::AES256.new(:CBC)
        cipher.encrypt
        cipher.key = @enc_key
        iv = cipher.random_iv
        ct = cipher.update(data) + cipher.final
        blob = Base64.strict_encode64(iv + ct)
        tag = OpenSSL::HMAC.digest(OpenSSL::Digest.new('sha256'), @mac_key, "#{FORMAT_TAG}.#{blob}")
        "#{FORMAT_TAG}.#{blob}.#{Base64.strict_encode64(tag)}"
      end

      # Verifies the MAC first, then decrypts. Returns the original object
      # or nil on any tamper / corruption / key mismatch.
      def unseal(blob)
        return nil if blob.nil?

        parts = blob.to_s.split('.', -1)
        return nil unless parts.length == 3 && parts[0] == FORMAT_TAG

        expected = OpenSSL::HMAC.digest(OpenSSL::Digest.new('sha256'), @mac_key, "#{parts[0]}.#{parts[1]}")
        actual = Base64.decode64(parts[2]) rescue nil
        return nil if actual.nil? || actual.bytesize != expected.bytesize
        return nil unless bytes_equal?(actual, expected)

        cipher = OpenSSL::Cipher::AES256.new(:CBC)
        cipher.decrypt
        cipher.key = @enc_key
        iv_plus_ct = Base64.decode64(parts[1]) rescue nil
        return nil if iv_plus_ct.nil? || iv_plus_ct.bytesize <= cipher.block_size

        cipher.iv = iv_plus_ct[0, cipher.block_size]
        plain = cipher.update(iv_plus_ct[cipher.block_size..]) + cipher.final
        JSON.parse(plain)
      rescue StandardError
        nil
      end

      private

      # Constant-time byte comparison (mac check).
      def bytes_equal?(a, b)
        return false unless a.bytesize == b.bytesize

        diff = 0
        a.bytes.each_index { |i| diff |= (a.bytes[i] ^ b.bytes[i]) }
        diff.zero?
      end
    end
  end
end
