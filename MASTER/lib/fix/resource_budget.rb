# frozen_string_literal: true

require "etc"
require_relative "../io/exec"
require_relative "../ground/boot_receipt"

module Master
  module Fix
    # Measures cheap host/process signals before expensive optional work.
    # Critical pressure sheds model work; deterministic scans and file fixes can
    # still finish and report truthfully.
    class ResourceBudget
      DEFAULTS = {
        load_avg_1m: { warn: 1.2, crit: 2.0 },
        master_rss_mb: { warn: 384, crit: 640 },
        fd_count: { warn: 384, crit: 768 },
        thread_count: { warn: 24, crit: 48 },
        process_count: { warn: 192, crit: 384 },
        disk_free_gb: { warn: 8, crit: 3 },
      }.freeze

      # Share of physical memory this process may hold before model work is shed.
      # DEFAULTS is the floor, sized for vm23's 1 GB, where 20% of RAM is under it
      # and nothing changes; a 16 GB laptop gets 3.2 GB, which the 768 MB figure
      # never allowed for: pass 1 alone crossed it and every model fix was shed.
      RSS_SHARE = { "warn" => 0.10, "crit" => 0.20 }.freeze

      attr_reader :root
      MEASURE_TTL_S = 2

      def initialize(root:, config: nil, clock: Process::CLOCK_MONOTONIC, cpus: Etc.nprocessors, platform: RUBY_PLATFORM, memory_mb: nil)
        @root = root
        @config = config || Master::Ops::ProcessBudget.config
        @clock = clock
        @cpus = [cpus.to_i, 1].max
        @memory_mb = memory_mb
        @platform = platform.to_s[/darwin|openbsd|linux/]
        @last_measurement_at = nil
        @last_measurement = nil
        @last_cpu_sample = nil
      end

      def measure
        now = Process.clock_gettime(@clock)
        return @last_measurement if @last_measurement && @last_measurement_at &&
          now - @last_measurement_at < MEASURE_TTL_S

        values = {
          load_avg_1m: load_average,
          rss_mb:,
          cgroup_memory_ratio:,
          fd_count:,
          thread_count: Thread.list.size,
          process_count:,
          disk_free_gb:,
          network: network_available,
          llm_quota_exhausted:,
        }
        @last_measurement = classify(values).merge(measured_at: now, values:)
        @last_measurement_at = now
        @last_measurement
      rescue StandardError => e
        { state: :critical, reasons: ["resource measurement failed: #{e.message}"], values: {} }
      end

      def critical?(measurement) = measurement[:state] == :critical
      def warning?(measurement) = measurement[:state] == :warning

      # Disk exhaustion can corrupt the run's own evidence and prevent its
      # final report. Unlike load or RSS pressure, it must stop writes early.
      def disk_critical?(measurement)
        free_gb = measurement.dig(:values, :disk_free_gb)
        # A failure in another resource probe must not be mistaken for full
        # disk. Recheck the disk independently, then fail closed only if that
        # specific measurement is still unavailable.
        free_gb = disk_free_gb if free_gb.nil?
        return true if free_gb.nil?

        free_gb <= resource_limit("disk_free_gb", "crit")
      end

      # Shared by long-running operators that must stop children before disk
      # pressure prevents their tests, journals or final reports from landing.
      def disk_free_gb_for(path = @root) = disk_free_gb(path)

      # The one-minute load and the warn line it is held to (load_avg_1m warn per CPU), for a caller
      # that waits for the host rather than shedding its work. The load is nil when it cannot be read.
      def load_pressure = [load_average, limit("load_avg_1m", "warn", DEFAULTS[:load_avg_1m][:warn]) * @cpus]

      private

      # state only ever escalates within one classify call (:ok -> :warning ->
      # :critical), never downgrades -- each helper below takes the
      # accumulated [state, reasons] and returns the same or an escalated
      # pair, in the exact same check order the single method used to run
      # inline, so a later warn-level check can never undo an earlier
      # critical the way `state == :ok` guards already prevented.
      def classify(values)
        state, reasons = classify_resource_checks(values)
        state, reasons = classify_disk(values, state, reasons)
        classify_network_and_quota(values, state, reasons)
      end

      def resource_checks_table
        [
          # Load average counts runnable work across every CPU, so the limits
          # are per CPU: vm23's one vCPU reads them as written.
          [:load_avg_1m, limit("load_avg_1m", "warn", DEFAULTS[:load_avg_1m][:warn]) * @cpus,
           limit("load_avg_1m", "crit", DEFAULTS[:load_avg_1m][:crit]) * @cpus],
          [:rss_mb, rss_limit("warn"), rss_limit("crit")],
          [:cgroup_memory_ratio, 0.80, 0.92],
          [:fd_count, resource_limit("fd_count", "warn"), resource_limit("fd_count", "crit")],
          [:thread_count, resource_limit("thread_count", "warn"), resource_limit("thread_count", "crit")],
          [:process_count, resource_limit("process_count", "warn"), resource_limit("process_count", "crit")],
        ]
      end

      def classify_resource_checks(values)
        reasons = []
        state = :ok
        resource_checks_table.each do |name, warn_at, crit_at|
          value = values[name]
          next unless value

          state, note = classify_one_check(state, name, value, warn_at, crit_at)
          reasons << note if note
        end
        [state, reasons]
      end

      def classify_one_check(state, name, value, warn_at, crit_at)
        if value >= crit_at
          [:critical, "#{name}=#{value} >= #{crit_at}"]
        elsif value >= warn_at && state == :ok
          [:warning, "#{name}=#{value} >= #{warn_at}"]
        else
          [state, nil]
        end
      end

      # Free space in gigabytes, low meaning worse. A percentage of the volume
      # read 94%-full on a 228 GB Mac as a warning at 14 GB free, when a run
      # writes a few hundred megabytes.
      def classify_disk(values, state, reasons)
        disk = values[:disk_free_gb]
        crit = resource_limit("disk_free_gb", "crit")
        warn = resource_limit("disk_free_gb", "warn")
        if disk && disk <= crit
          [:critical, reasons + ["disk_free_gb=#{disk} <= #{crit}"]]
        elsif disk && disk <= warn && state == :ok
          [:warning, reasons + ["disk_free_gb=#{disk} <= #{warn}"]]
        else
          [state, reasons]
        end
      end

      def classify_network_and_quota(values, state, reasons)
        if values[:network] == false && state == :ok
          state = :warning
          reasons += ["network=offline"]
        end

        exhausted = values[:llm_quota_exhausted].to_i
        if exhausted.positive? && state == :ok
          state = :warning
          reasons += ["llm_quota_exhausted=#{exhausted}"]
        end
        { state:, reasons: }
      end

      def resource_limit(name, level)
        platform = @platform && @config.dig("resources", name, @platform, level).to_f
        return platform if platform&.positive?

        configured = @config.dig("resources", name, level).to_f
        return configured if configured.positive?

        DEFAULTS.fetch(name.to_sym).fetch(level.to_sym)
      end

      def rss_limit(level)
        configured = @config.dig("load", "master_rss_mb", level).to_f
        return configured if configured.positive?

        floor = DEFAULTS[:master_rss_mb].fetch(level.to_sym)
        memory = physical_memory_mb
        memory ? [floor, (memory * RSS_SHARE.fetch(level)).round].max : floor
      end

      def physical_memory_mb
        return @memory_mb if @memory_mb

        @memory_mb = detect_physical_memory_mb
      end

      def detect_physical_memory_mb
        if File.file?("/proc/meminfo")
          kb = File.read("/proc/meminfo")[/^MemTotal:\s+(\d+) kB$/, 1]
          host = kb.to_i / 1024.0 if kb
          limit = linux_memory_groups.map { |dir, ceiling, _usage| memory_bytes(File.join(dir, ceiling)) }.compact.min
          return [host, limit && limit / 1_048_576.0].compact.min
        end
        sysctl = ["/sbin/sysctl", "/usr/sbin/sysctl"].find { |bin| File.executable?(bin) }
        return unless sysctl

        key = @platform == "darwin" ? "hw.memsize" : "hw.physmem"
        out, status = Master::Io::Exec.capture2e(sysctl, "-n", key)
        status.success? ? out.to_i / (1024 * 1024) : nil
      rescue StandardError
        nil
      end

      # Include ancestors: a child can be unlimited inside a bounded parent.
      def linux_memory_groups
        return [] unless @platform == "linux"

        rows = File.readlines("/proc/self/cgroup", chomp: true)
        groups = rows.flat_map do |row|
          _, controllers, path = row.split(":", 3)
          next [] unless path&.start_with?("/") && !path.split("/").include?("..")
          next [] unless controllers.empty? || controllers.split(",").include?("memory")

          root, ceiling, usage = controllers.empty? ?
            ["/sys/fs/cgroup", "memory.max", "memory.current"] :
            ["/sys/fs/cgroup/memory", "memory.limit_in_bytes", "memory.usage_in_bytes"]
          dir = File.join(root, path)
          result = []
          loop do
            result << [dir, ceiling, usage]
            break if dir == root
            dir = File.dirname(dir)
            break unless dir == root || dir.start_with?(root + "/")
          end
          result << [root, ceiling, usage]
          result
        end
        groups.uniq
      rescue SystemCallError
        []
      end

      def memory_bytes(path)
        raw = File.read(path).strip
        return unless raw.match?(/\A\d+\z/)

        bytes = raw.to_i
        # Cgroup v1 represents unlimited with a page-aligned LONG_MAX.
        bytes if bytes < (1 << 60)
      rescue SystemCallError
        nil
      end

      def cgroup_memory_ratio
        linux_memory_groups.filter_map do |dir, ceiling, usage|
          maximum = memory_bytes(File.join(dir, ceiling))
          current = memory_bytes(File.join(dir, usage))
          current.fdiv(maximum) if maximum&.positive? && current
        end.max
      end

      def limit(section, key, fallback)
        @config.dig("load", section, key).to_f.then { |value| value.positive? ? value : fallback }
      end

      # Inside a container /proc/loadavg is the shared node's load, not this
      # process's pressure: the 2026-11-26 /fix RAILS/bsdports pass watched
      # the model gate defer every call at "load 44 is over 3.0" while the
      # container itself idled at under 1% of its two CPUs — the 44 was the
      # node's other tenants. When the kernel exposes this cgroup's own CPU
      # accounting, load is what we demand (average CPUs used over the
      # window since the last measurement, the same scale a load average
      # reports, so the configured ceilings keep their meaning); a first
      # reading is unmeasured until a second sample. Never substitute another
      # tenant's load for that missing interval, so the accounting is asked
      # first: a Linux image can carry sysctl too. Hosts without cgroup
      # accounting — macOS, OpenBSD, a VM with no controllers mounted — keep
      # the host load average.
      def load_average
        usage_ns = own_cpu_usage_ns
        return load_from_cpu_usage(usage_ns) if usage_ns

        host_load_average
      rescue StandardError
        nil
      end

      # OpenBSD keeps sysctl in /sbin, macOS in /usr/sbin; Linux reads /proc.
      def host_load_average
        sysctl = ["/sbin/sysctl", "/usr/sbin/sysctl"].find { |path| File.executable?(path) }
        if sysctl
          out, status = Master::Io::Exec.capture2e(sysctl, "-n", "vm.loadavg")
          return out.to_s[/\d+(?:\.\d+)?/]&.to_f if status.success?
        end
        File.read("/proc/loadavg").to_f if File.file?("/proc/loadavg")
      end

      # The container's own CPU time in nanoseconds, one accounting file per
      # cgroup generation. Inside the container /sys/fs/cgroup is already
      # namespaced to this cgroup, so the root file is our own usage; a
      # dedicated Linux host reports the whole machine there, which is the
      # pressure a load average was measuring anyway.
      def own_cpu_usage_ns
        v2 = "/sys/fs/cgroup/cpu.stat"
        if File.file?(v2)
          File.read(v2)[/usage_usec (\d+)/, 1]&.to_f&.*(1000)
        else
          ["/sys/fs/cgroup/cpu,cpuacct/cpuacct.usage", "/sys/fs/cgroup/cpuacct/cpuacct.usage"]
            .filter_map { |path| File.read(path).to_f if File.file?(path) }
            .first
        end
      rescue StandardError
        nil
      end

      def load_from_cpu_usage(usage_ns)
        now = clock_now
        previous = @last_cpu_sample
        @last_cpu_sample = [usage_ns, now]
        return unless previous

        elapsed = now - previous[1]
        return unless elapsed.positive?

        ((usage_ns - previous[0]) / 1e9 / elapsed).clamp(0.0, nil)
      end

      def clock_now
        Process.clock_gettime(@clock)
      end

      def rss_mb
        if File.file?("/proc/self/status")
          kb = File.read("/proc/self/status")[/^VmRSS:\s+(\d+) kB$/, 1]
          return kb.to_i / 1024.0 if kb
        end
        out, status = Master::Io::Exec.capture2e("ps", "-o", "rss=", "-p", Process.pid.to_s)
        status.success? ? out.to_i / 1024.0 : nil
      rescue StandardError
        nil
      end

      def fd_count
        fd_dir = "/proc/self/fd"
        return Dir.children(fd_dir).size if Dir.exist?(fd_dir)

        fd_dir = "/dev/fd"
        return Dir.children(fd_dir).size if Dir.exist?(fd_dir)

        nil
      rescue StandardError
        nil
      end

      def process_count
        out, status = Master::Io::Exec.capture2e("ps", "-axo", "pid=")
        status.success? ? out.lines.size : nil
      rescue StandardError
        nil
      end

      def network_available
        Master::Ground::BootReceipt.network?
      end

      def llm_quota_exhausted
        return 0 unless defined?(Master::Io::ModelQuota)

        Master::Io::ModelQuota.exhausted_models.size
      rescue StandardError
        nil
      end

      # df -kP exposes available space in KiB. Validate its header and value:
      # malformed output must be unavailable, not a fabricated 0.0 GB reading.
      def disk_free_gb(path = @root)
        out, status = Master::Io::Exec.capture2e("df", "-kP", path)
        return unless status.success?

        lines = out.to_s.lines.map(&:strip).reject(&:empty?)
        header = lines.first&.split
        available_index = header&.index { |column| %w[Available Avail].include?(column) }
        return unless available_index

        available_kib = lines.drop(1).last&.split&.[](available_index)
        return unless available_kib&.match?(/\A\d+\z/)

        (available_kib.to_i / (1024 * 1024.0)).round(1)
      rescue StandardError
        nil
      end
    end
  end
end
