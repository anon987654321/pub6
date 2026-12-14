# frozen_string_literal: true

require_relative "release"
require_relative "../../../lib/master/release_schedule"

module Deploy
  # One daily workstation job. Publisher credentials never enter the release
  # transport, scheduler plist or production environment.
  class AffiliateCatalogue
    APPS = %w[brgen amber].freeze
    CONFIG_KEYS = %w[TRADEDOUBLER_SITE_ID TRADEDOUBLER_APPROVED_HOSTS TRADEDOUBLER_MARKET
                     TRADEDOUBLER_PRODUCTS_TOKEN TRADEDOUBLER_VOUCHERS_TOKEN TRADEDOUBLER_FEED_IDS
                     TRADEDOUBLER_LANGUAGE].freeze
    REQUIRED = CONFIG_KEYS.first(4).freeze
    DB_ID = "_affiliate_catalogue"

    def initialize(root:, state_dir:, io: $stdout)
      @root = File.realpath(root)
      @state_dir = File.expand_path(state_dir)
      @io = io
    end

    def run(apps)
      raise ArgumentError, "production host: catalogue refresh prohibited" if Master::ProductionHost.detected?
      raise ArgumentError, "invalid catalogue scope" if apps.empty? || (apps - APPS).any?
      prepare_state
      with_lease { apps.map { |app| refresh(app) }.all? }
    end

    def prepare_state
      FileUtils.mkdir_p(@state_dir, mode: 0o700)
      stat = File.lstat(@state_dir)
      raise ArgumentError, "unsafe catalogue state directory" unless stat.directory? &&
        stat.uid == Process.euid && (stat.mode & 0o077).zero?
    end

    private

    def with_lease
      path = File.join(@state_dir, "refresh.lock")
      File.open(path, File::RDWR | File::CREAT | File::NOFOLLOW | File::NONBLOCK, 0o600) do |file|
        verify_private(file, 1024)
        raise ArgumentError, "catalogue refresh already running" unless file.flock(File::LOCK_EX | File::LOCK_NB)
        yield
      end
    end

    def verify_private(file, limit)
      stat = file.stat
      raise ArgumentError, "unsafe catalogue file permissions or size" unless stat.file? &&
        stat.uid == Process.euid && stat.nlink == 1 && (stat.mode & 0o077).zero? && stat.size <= limit
    end

    def credentials(app)
      File.open(File.join(@state_dir, "#{app}.json"), File::RDONLY | File::NOFOLLOW | File::NONBLOCK) do |file|
        verify_private(file, 16_384)
        values = JSON.parse(file.read(16_385))
        unless values.is_a?(Hash) && (values.keys - CONFIG_KEYS).empty? &&
               REQUIRED.all? { |key| values[key].is_a?(String) && !values[key].empty? } &&
               values.values.all? { |value| value.is_a?(String) && value.bytesize <= 4096 && !value.include?("\0") }
          raise ArgumentError, "invalid publisher configuration"
        end
        values
      end
    end

    def refresh(app)
      config = credentials(app)
      Dir.mktmpdir("affiliate-", @state_dir) do |dir|
        path = File.join(dir, "snapshot.json")
        env = import_environment(config, path)
        run_local(app, env, "affiliate:catalog:prepare")
        run_local(app, env, "affiliate:catalog:export")
        RailsRelease.new(root: @root, app:, io: @io).refresh_affiliate_catalogue!(path)
      end
      @io.puts "catalogue0: #{app} PASS"
      true
    rescue RailsRelease::TransportUnconfirmed
      @io.puts "catalogue0: #{app} INCONCLUSIVE transport; apply lock retained; stop fleet refresh"
      raise
    rescue ArgumentError, JSON::ParserError, SystemCallError, RailsRelease::Failure => error
      # Do not echo arbitrary exception text: an upstream error can contain a token.
      @io.puts "catalogue0: #{app} FAIL #{error.class}; inspect local configuration and host receipts"
      false
    end

    def import_environment(config, path)
      scrub = ENV.keys.grep(/\A(?:TRADEDOUBLER_|AFFILIATE_|DATABASE_URL\z|.*_DATABASE_URL\z)/).to_h { |key| [key, nil] }
      scrub.merge(config).merge(
        "RAILS_ENV" => "test", "RACK_ENV" => "test", "TEST_DB_ID" => DB_ID,
        "PUB6_ROOT" => @root, "AFFILIATE_IMPORT_OFF_HOST" => "1", "AFFILIATE_SNAPSHOT" => path,
        "AFFILIATE_CATALOGUE_DB_DIR" => File.dirname(path),
        "TRADEDOUBLER_IMPORT_MODE" => "search", "BUNDLE_GEMFILE" => nil
      )
    end

    def run_local(app, env, task)
      cwd = File.join(@root, "RAILS", app)
      _, status = Master::ProcessRunner.capture([env, RbConfig.ruby, "bin/rails", task], cwd:, timeout: 900)
      unless status.zero?
        @io.puts "catalogue0: #{app} #{task} FAIL exit: #{status}"
        raise ArgumentError, "catalogue preparation failed"
      end

      @io.puts "catalogue0: #{app} #{task} PASS"
    end
  end

  class AffiliateCatalogueSchedule < ReleaseSchedule
    def label = "no.brgen.master.affiliate.#{Digest::SHA256.hexdigest(@root)[0, 12]}"

    private

    def interval = 86_400
    def command_args(ruby) = [ruby, File.join(@root, "MASTER/tools/rails/operator/affiliate_catalogue.rb"), "all"]
    def schedule_marker = "MASTER_AFFILIATE_SCHEDULED"
    def log_path = File.join(@state_dir, "affiliate.log")
  end
end

if $PROGRAM_NAME == __FILE__
  root = File.realpath(File.join(__dir__, "../../../.."))
  state_dir = File.join(Dir.home, ".config", "pub6", "affiliate")
  begin
    case ARGV
    when %w[all --schedule]
      Deploy::AffiliateCatalogueSchedule.new(root:, state_dir:).install
    when ["all"], ["brgen"], ["amber"]
      apps = ARGV == ["all"] ? Deploy::AffiliateCatalogue::APPS : ARGV
      exit(Deploy::AffiliateCatalogue.new(root:, state_dir:).run(apps) ? 0 : 1)
    else
      abort "usage: ruby MASTER/tools/rails/operator/affiliate_catalogue.rb all|brgen|amber [--schedule (all only)]"
    end
  rescue ArgumentError, SystemCallError, Deploy::RailsRelease::Failure => error
    abort "catalogue0: FAIL #{error.class}"
  end
end
