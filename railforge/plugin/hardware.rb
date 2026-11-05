# frozen_string_literal: true
# RailForge Pro -- Hardware fingerprint (PC-binding for licensing).
#
# Produces the SAME id format as the original Railing Suite so keys that
# were generated against a customer's machine code remain valid.

require 'openssl'

module RailForge
  module Plugin
    module Hardware
      module_function

      # Windows: MachineGuid (HKLM\SOFTWARE\Microsoft\Cryptography).
      # Fallback (or non-Windows): SHA256 of host+user environment.
      # Result: 16-char uppercase hex.
      def id
        is_windows = RUBY_PLATFORM =~ /mswin|mingw|cygwin/
        guid = ''

        if is_windows
          begin
            require 'win32/registry'
            Win32::Registry::HKEY_LOCAL_MACHINE.open('SOFTWARE\Microsoft\Cryptography') do |reg|
              guid = reg['MachineGuid'] rescue ''
            end
          rescue StandardError
            guid = ''
          end
        end

        return OpenSSL::Digest::SHA256.hexdigest(guid)[0, 16].upcase unless guid.nil? || guid.empty?

        comp = ENV['COMPUTERNAME'] || ENV['HOSTNAME'] || 'PC'
        user = ENV['USERNAME'] || ENV['USER'] || 'USER'
        OpenSSL::Digest::SHA256.hexdigest("#{comp}-#{user}")[0, 16].upcase
      rescue StandardError
        '0000000000000000'
      end

      alias hwid id

      # Seed for the encryption key derivation. Derived from the hardware
      # id + a fixed product salt, so encrypted data stays bound to this PC.
      def vault_seed
        OpenSSL::Digest::SHA256.hexdigest("railforge|vault|#{id}")
      end
    end
  end
end
