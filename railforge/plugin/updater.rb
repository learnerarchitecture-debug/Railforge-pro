# frozen_string_literal: true
# RailForge Pro -- Auto-updater over a public GitHub repository.
#
# Flow (detect -> download -> install):
#   check    : GET api.github.com/repos/<owner>/<repo>/releases/latest
#   download : streams the release's .rbz asset to SketchUp's temp dir
#   install  : Sketchup.install_from_archive(path) on the MAIN thread
#
# Network work runs on a background worker thread; SketchUp API calls are
# only made from the main thread (the UI polls a state snapshot and
# triggers the install step when the download is ready).

require 'net/http'
require 'uri'
require 'json'
require 'fileutils'

module RailForge
  module Plugin
    class Updater
      GITHUB_API_LATEST = 'https://api.github.com/repos/%s/releases/latest'
      DEFAULT_REPO = 'learnerarchitecture-debug/Railforge-pro'

      STATES = %i[idle checking downloading ready installing installed error].freeze

      class Error < StandardError; end

      attr_reader :latest

      def initialize
        @mutex = Mutex.new
        @repo = ''
        @status = :idle
        @message = ''
        @pct = nil
        @bytes_received = 0
        @bytes_total = 0
        @latest = nil
        @downloaded_path = nil
        @thread = nil
      end

      # ---- public API (main thread convenience) --------------------------

      # Synchronous check; returns the status snapshot hash.
      def check_now(repo)
        repo = sanitize_repo(repo.to_s)
        repo = DEFAULT_REPO if repo.empty?
        raise Error, "Repository name looks invalid: '#{repo}'" unless repo.match?(%r{\A[\w.-]+/[\w.-]+\z})

        with_state(:checking, repo) do
          payload = http_get_json(latest_url(repo))
          info = self.class.parse_release_json(payload)
          raise Error, info if info.is_a?(String)

          cur = self.class.semver(RailForge::VERSION)
          new = self.class.semver(info[:version])
          if new <= cur
            set(status: :idle, message: "You are up to date (v#{RailForge::VERSION}).")
            snapshot
          else
            set(latest: info, status: :idle,
                message: "Update found: v#{info[:version]} (installed v#{RailForge::VERSION}).")
            snapshot
          end
        end
      rescue Updater::Error, StandardError => e
        fail_state(e.message)
      end

      # Background check + download + registers result; install must then
      # be triggered from the main thread via install_now.
      # +temp_dir+ must be precomputed by the caller (main thread).
      def start_check_and_download(repo, temp_dir, download_now: true)
        busy = false
        @mutex.synchronize do
          busy = worker_busy?
          unless busy
            # A new check invalidates any previously downloaded package so the
            # Install button can never install a stale release.
            @latest = nil
            @downloaded_path = nil
            @bytes_received = 0
            @bytes_total = 0
            set_locked(status: :checking, repo: repo, message: 'Checking GitHub...', pct: nil)
          end
        end
        # Never call snapshot while holding the mutex: it locks again and
        # Ruby raises ThreadError on recursive locking.
        return snapshot if busy

        @thread = Thread.new do
          begin
            snap = check_now(repo)
            info = @mutex.synchronize { @latest }
            if download_now && info
              download_to(info, temp_dir)
            end
          rescue StandardError => e
            # check_now / download_to already reported; keep last state.
            fail_state(e.message) unless @mutex.synchronize { @status == :error }
          end
        end
        snapshot
      end

      # Downloads the currently found release asset. Runs on the calling
      # thread when invoked directly, or inside a worker for async use.
      def download_to(info, temp_dir)
        return snapshot unless info.is_a?(Hash) && info[:asset_url]

        filename = info[:asset_name].to_s.empty? ? 'railforge-release.rbz' : File.basename(info[:asset_name].to_s)
        safe_version = info[:version].to_s.gsub(/[^0-9A-Za-z._-]/, '_')
        dest = File.join(temp_dir.to_s, "railforge_update_#{safe_version}_#{filename}")

        with_state(:downloading) do
          count = http_download(info[:asset_url], dest) do |received, total|
            report_progress(received, total)
          end
          @mutex.synchronize do
            @downloaded_path = dest
            @bytes_received = count
            @status = :ready
            @message = "Downloaded v#{info[:version]} — ready to install."
          end
        end
        snapshot
      rescue StandardError => e
        # Never leave a truncated .rbz behind that a user could try to install.
        begin
          File.delete(dest) if dest && File.exist?(dest)
        rescue StandardError
          nil
        end
        fail_state("Download failed: #{e.message}")
      end

      # MUST be called from the main (SketchUp UI) thread.
      def install_now
        path = @mutex.synchronize { @downloaded_path }
        if path.nil? || !File.exist?(path.to_s)
          return { ok: false, error: 'No downloaded update file found. Check for updates first.' }
        end

        unless defined?(Sketchup) && Sketchup.respond_to?(:install_from_archive)
          return { ok: false, install_path: path,
                   error: 'This SketchUp build cannot auto-install. Install the downloaded .rbz manually via Extension Manager.' }
        end

        begin
          ok = install_archive(path)
          result = { ok: ok.to_s == 'true', install_path: path }
          @mutex.synchronize do
            @status = ok ? :installed : :idle
            @message = ok ? 'Installed. SketchUp may ask you to restart to finish the update.' : 'Install was cancelled.'
          end
          result
        rescue Interrupt
          @mutex.synchronize do
            @status = :idle
            @message = 'Install cancelled.'
          end
          { ok: false, cancelled: true, install_path: path }
        rescue StandardError => e
          fail_state("Install failed: #{e.message}")
          { ok: false, error: e.message, install_path: path }
        end
      end

      # SketchUp 2019+ exposes install_from_archive. The second argument
      # (suppress the untrusted-source warning for our own signed update)
      # was added later, so fall back to the one-argument form on old builds.
      def install_archive(path)
        Sketchup.install_from_archive(path, false)
      rescue ArgumentError
        Sketchup.install_from_archive(path)
      end

      # Snapshot for UI polling (plain JSON-safe Hash).
      def snapshot
        @mutex.synchronize do
          inst = @latest.is_a?(Hash) ? @latest.dup : nil
          {
            'state' => @status.to_s,
            'message' => @message,
            'pct' => @pct,
            'bytes_received' => @bytes_received,
            'bytes_total' => @bytes_total,
            'repo' => @repo,
            'downloaded' => @downloaded_path && File.exist?(@downloaded_path) ? @downloaded_path : nil,
            'installed_version' => RailForge::VERSION,
            'latest' => inst ? {
              'version' => inst[:version].to_s,
              'name' => inst[:name].to_s,
              'page' => inst[:page].to_s
            } : nil
          }
        end
      end

      def worker_busy?
        @thread && @thread.alive?
      end

      # ---- deep plumbing --------------------------------------------------

      def with_state(status, repo = nil)
        @mutex.synchronize do
          @status = status
          @repo = repo if repo
          @pct = nil
        end
        yield
      end

      def set(status: nil, message: nil, pct: nil, latest: nil, repo: nil)
        @mutex.synchronize do
          set_locked(status: status, message: message, pct: pct, latest: latest, repo: repo)
        end
      end

      # Caller must already hold @mutex.
      def set_locked(status: nil, message: nil, pct: nil, latest: nil, repo: nil)
        @status = status if status
        @message = message if message
        @pct = pct if !pct.nil?
        @latest = latest if latest
        @repo = repo if repo
      end

      def report_progress(received, total)
        @mutex.synchronize do
          @bytes_received = received
          @bytes_total = total
          @pct = total > 0 ? (received * 100.0 / total).round(1) : nil
        end
      end

      def fail_state(message)
        @mutex.synchronize do
          @status = :error
          @message = message.to_s
          @pct = nil
        end
        snapshot
      end

      def latest_url(repo)
        # Keep the owner/repo separator literal: GitHub's API path is
        # /repos/<owner>/<repo>, not /repos/<owner>%2F<repo>.
        owner, name = repo.to_s.split('/', 2)
        safe = [owner, name].map { |seg| URI.encode_www_form_component(seg.to_s) }.join('/')
        format(GITHUB_API_LATEST, safe)
      end

      def sanitize_repo(repo)
        repo.to_s.strip
            .sub(%r{\Ahttps?://github\.com/}i, '')
            .sub(/\.git\z/i, '')
            .sub(%r{/+\z}, '')
            .strip
      end

      def user_agent
        "RailForge/#{RailForge::VERSION} (SketchUp plugin updater)"
      end

      # GET with redirect following + UA; returns parsed JSON body.
      def http_get_json(url)
        body = http_fetch(url, 5) do |resp|
          code = resp.code.to_i
          case code
          when 200..299 then resp.body
          when 404 then raise Error, 'GitHub could not find any release for this repository. Publish a release with a .rbz asset.'
          when 403 then raise Error, 'GitHub API rate limit reached (or repo not public). Try again later.'
          else raise Error, "GitHub returned HTTP #{code}."
          end
        end
        JSON.parse(body)
      end

      def http_fetch(url, hops_left, &block)
        raise Error, 'Too many redirects.' if hops_left <= 0

        uri = URI(url)
        http = Net::HTTP.new(uri.host, uri.port)
        http.use_ssl = uri.scheme == 'https'
        http.open_timeout = 10
        http.read_timeout = 60
        req = Net::HTTP::Get.new(uri.request_uri)
        req['User-Agent'] = user_agent
        req['Accept'] = 'application/vnd.github+json'
        http.start do
          resp = http.request(req)
          if resp.is_a?(Net::HTTPRedirection) && resp['location']
            return http_fetch(URI.join(uri, resp['location']).to_s, hops_left - 1, &block)
          end
          block.call(resp)
        end
      end

      # Streaming download with progress callback (received, total)->bytes.
      # GitHub release assets redirect to a signed CDN URL, so redirects
      # must be followed here as well (http_fetch already does it for JSON).
      def http_download(url, dest_path, hops_left = 5)
        raise Error, 'Too many redirects.' if hops_left <= 0

        uri = URI(url)
        http = Net::HTTP.new(uri.host, uri.port)
        http.use_ssl = uri.scheme == 'https'
        http.open_timeout = 15
        http.read_timeout = 300
        received = 0
        redirect_to = nil

        http.start do
          req = Net::HTTP::Get.new(uri.request_uri)
          req['User-Agent'] = user_agent
          http.request(req) do |resp|
            code = resp.code.to_i
            if code >= 300 && code < 400 && resp['location']
              target = URI.join(uri, resp['location'])
              unless %w[http https].include?(target.scheme)
                raise Error, "Download redirected to unsupported URL: #{target.scheme}"
              end
              redirect_to = target.to_s
              next
            end

            raise Error, "Download returned HTTP #{resp.code}." unless code >= 200 && code < 300

            total = resp.content_length.to_i
            FileUtils.mkdir_p(File.dirname(dest_path))
            File.open(dest_path, 'wb') do |f|
              resp.read_body do |chunk|
                f.write(chunk)
                received += chunk.bytesize
                yield(received, total) if block_given?
              end
            end
          end
        end

        return http_download(redirect_to, dest_path, hops_left - 1) if redirect_to

        received
      end

      # ---- pure helpers (unit tested) --------------------------------------

      # Parses a /releases/latest JSON payload (Hash).
      # Returns { version, name, tag, page, asset_url, asset_name, asset_size }
      # or raises-pass String message when no usable asset.
      def self.parse_release_json(payload)
        unless payload.is_a?(Hash) && payload['tag_name']
          return 'GitHub could not find a public release for this repository. Publish one (tag it) and attach a .rbz asset.'
        end

        assets = (payload['assets'] || []).select do |a|
          a.is_a?(Hash) && a['name'].to_s.downcase.end_with?('.rbz')
        end
        if assets.empty?
          return "Latest release '#{payload['tag_name']}' has no .rbz asset attached yet."
        end

        asset = assets.max_by { |a| a['size'].to_i }
        {
          version: semver_version_string(payload['tag_name'].to_s),
          name: payload['name'].to_s.empty? ? payload['tag_name'].to_s : payload['name'].to_s,
          tag: payload['tag_name'].to_s,
          page: payload['html_url'].to_s,
          asset_url: asset['browser_download_url'].to_s,
          asset_name: asset['name'].to_s,
          asset_size: asset['size'].to_i
        }
      end

      def self.semver_version_string(tag)
        tag.sub(%r{\A[vV]\s*}, '')
      end

      # Compare helper: "2.1.3" -> [2, 1, 3, 0]
      def self.semver(v)
        nums = v.to_s.strip.sub(%r{\A[vV]\s*}, '').split(/[^0-9]+/).reject(&:empty?).map(&:to_i)
        nums = [0] if nums.empty?
        (nums + [0, 0, 0, 0]).first(4)
      end
    end

    class Error < StandardError; end
  end
end
