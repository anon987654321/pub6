# frozen_string_literal: true

require_relative "repo_tools"

module Master
  # Read-only observation of an authorised external Git root. No local effect
  # may cross into it: only read-only git commands run, and nothing is ever
  # written to the external root. Roots are authorised through
  # MASTER_EXTERNAL_ROOTS (comma-separated absolute paths).
  module ExternalRoot
    # Authorized external roots from the environment.
    def self.authorized_roots(env: ENV)
      raw = env["MASTER_EXTERNAL_ROOTS"].to_s
      raw.split(",").map(&:strip).reject(&:empty?).filter_map do |path|
        File.realpath(path)
      rescue Errno::ENOENT
        nil # a stale entry authorizes nothing; it must not revoke the valid roots beside it
      end
    end

    # Is root authorized for read-only external observation?
    def self.authorized?(root, env: ENV)
      authorized_roots(env: env).include?(File.realpath(root))
    rescue Errno::ENOENT
      false
    end

    # List tracked text files in an authorized external root.
    def self.tracked(root, paths = [], env: ENV)
      ensure_authorized!(root, env: env)
      RepoTools.tracked(root, paths)
    end

    # Read one tracked file from an authorized external root.
    def self.read_file(root, path, env: ENV)
      ensure_authorized!(root, env: env)
      RepoTools.read_file(root, path)
    end

    # Grep tracked files in an authorized external root.
    def self.grep(root, pattern, paths = [], limit: 200, env: ENV)
      ensure_authorized!(root, env: env)
      RepoTools.grep(root, pattern, paths, limit: limit)
    end

    # Changed files in an authorized external root.
    def self.changed(root, env: ENV)
      ensure_authorized!(root, env: env)
      RepoTools.changed(root)
    end

    # Authorize and validate the root; raise if it is not an authorized git root.
    def self.ensure_authorized!(root, env: ENV)
      real = File.realpath(root)
      unless authorized?(real, env: env)
        raise ArgumentError, "external git root not authorized: #{real}"
      end
      unless File.directory?(File.join(real, ".git"))
        raise ArgumentError, "not a git repository: #{real}"
      end
    end

    private_class_method :ensure_authorized!
  end
end
