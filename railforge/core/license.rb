# frozen_string_literal: true
# RailForge Pro -- License validation (backwards compatible).
#
# The key format and HMAC secret are IDENTICAL to the Archinsights
# Railing Suite so every license ever issued keeps activating:
#   key = base64(json{email, hwid?, type, expires?}).hexhmac(SHA256)
#
# +validate+ takes injectable clock/hardware so the logic can be unit
# tested without SketchUp.

require 'openssl'
require 'base64'
require 'json'
require 'date'

module RailForge
  module Core
    module Licenses
      # Legacy-compatible shared secret (do NOT rotate without deprecating
      # all issued keys; keep in sync with the offline key generator).
      SECRET_KEY = 'ArchinsightsStudiosRailingSuiteSecretKey2026!'

      module_function

      def signature_of(payload_b64)
        OpenSSL::HMAC.hexdigest(OpenSSL::Digest.new('sha256'), SECRET_KEY, payload_b64)
      end

      # Full validation. Returns a Hash:
      #   { valid: true,  type:, user:, expires: }
      #   { valid: false, message: }
      #
      # +local_hwid+    : this machine's hardware ID (required to bind)
      # +stored_hwid+   : PC lock stored at first activation ("")
      # +today+         : Date-like (defaults to Date.today)
      def validate(key, email, local_hwid:, stored_hwid: '', today: nil)
        today ||= Date.today
        return { valid: false, message: 'No license key entered.' } if key.nil? || key.to_s.strip.empty?
        return { valid: false, message: 'Activation email is required.' } if email.nil? || email.to_s.strip.empty?

        parts = key.to_s.strip.split('.')
        return { valid: false, message: 'Invalid key format.' } unless parts.size == 2

        payload_b64, signature = parts
        expected_sig = signature_of(payload_b64)
        if expected_sig != signature
          return { valid: false, message: 'License key verification failed (signature mismatch).' }
        end

        begin
          payload_str = Base64.decode64(payload_b64)
          data = JSON.parse(payload_str)
        rescue StandardError
          return { valid: false, message: 'Failed to decode license payload.' }
        end

        if data['email'].nil? || data['email'].to_s.strip.casecmp(email.to_s.strip) != 0
          return { valid: false, message: "Email mismatch. Key belongs to: #{data['email']}" }
        end

        if data['hwid'] && !data['hwid'].to_s.strip.empty?
          if data['hwid'].to_s.strip.upcase != local_hwid.to_s.strip.upcase
            return { valid: false, message: 'License key is node-locked to another PC.' }
          end
        end

        if stored_hwid && !stored_hwid.to_s.strip.empty?
          if stored_hwid.to_s.strip.upcase != local_hwid.to_s.strip.upcase
            return { valid: false, message: 'License lock error: This key is bound to another PC.' }
          end
        end

        if data['expires']
          begin
            expires_date = Date.parse(data['expires'].to_s)
            if today > expires_date
              return { valid: false, message: "License expired on #{data['expires']}." }
            end
          rescue ArgumentError, TypeError
            return { valid: false, message: 'Invalid expiration date in key.' }
          end
        end

        {
          valid: true,
          type: data['type'],
          user: data['user'],
          expires: data['expires'] || 'Permanent'
        }
      end
    end
  end
end
