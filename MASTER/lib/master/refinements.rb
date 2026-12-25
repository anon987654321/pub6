# frozen_string_literal: true

require "fileutils"
require "open3"
require "ripper"
require "pathname"
require "tsort"

require "digest"
require "json"
require "set"
require_relative "log"

module Master

  # Runs every applicable detector over a set of files. Nothing leaves the
  # population silently: binaries, oversized files and fixtures are reported.
  class Scan
    MAX_BYTES = 1_000_000
    # Bytes read to tell a binary from text before the full read is refused.
    PROBE_BYTES = 4096
    ALLOWANCES = "MASTER/scan_allowances.yml"
    FIXTURE_DIR = "test/fixtures/laws/"
    FIXTURE_REASON = "law fixture, written to be caught"

    def self.fixture?(path) = path.start_with?(FIXTURE_DIR, "MASTER/#{FIXTURE_DIR}")

    attr_reader :findings, :skipped, :files, :detector_laws, :binaries, :declared, :capability_skips

    # Files under the given paths: git's view (tracked plus unignored) when
    # inside a work tree, the filesystem otherwise.
    def self.files(root, paths = ["."])
      root = File.realpath(root)
      paths = paths.map do |path|
        full = File.expand_path(path, root)
        raise ArgumentError, "scope outside checkout: #{path}" unless full == root || full.start_with?("#{root}/")

        full == root ? "." : full.delete_prefix("#{root}/")
      end
      return [] if paths.empty?

      out, status = Open3.capture2("git", "--literal-pathspecs", "-C", root, "ls-files", "-co", "--exclude-standard", "-z", "--", *paths)
      list = if status.success?
               out.split("\0")
             else
               paths.flat_map do |path|
                 full = File.join(root, path)
                 File.directory?(full) ? Dir.glob("**/*", base: full, flags: File::FNM_DOTMATCH)
                   .select { |entry| File.file?(File.join(full, entry)) }
                   .map { |entry| path == "." ? entry : File.join(path, entry) } : [path]
               end
             end
      # Missing or empty requested scopes are evidence gaps, not successful scans.
      unmatched = paths.reject { |path| list.any? { |file| path == "." || file == path || file.start_with?("#{path}/") } }
      (list + unmatched).sort.uniq
    end

    # Files changed since BASE (committed + unstaged), intersected with the
    # normal path scope. BASE may be a revision, ref, or the empty tree.
    # When BASE is unset or blank, returns the full files(root, paths) list
    # so callers can share one code path. Evidence: test_scan_incremental.
    def self.changed_files(root, paths: ["."], base: ENV["BASE"])
      full = files(root, paths)
      return full if base.nil? || base.to_s.strip.empty?

      root = File.realpath(root)
      # Committed changes since base, plus the working tree and index.
      committed, status = Open3.capture2(
        "git", "--literal-pathspecs", "-C", root,
        "diff", "--name-only", "-z", "--diff-filter=ACMRT", "#{base.strip}...HEAD", "--", *paths
      )
      raise IOError, "incremental base unavailable: #{base}" unless status.success?

      unstaged, status = Open3.capture2(
        "git", "--literal-pathspecs", "-C", root,
        "diff", "--name-only", "-z", "--diff-filter=ACMRT", "HEAD", "--", *paths
      )
      raise IOError, "incremental working-tree diff unavailable" unless status.success?

      staged, status = Open3.capture2(
        "git", "--literal-pathspecs", "-C", root,
        "diff", "--name-only", "-z", "--diff-filter=ACMRT", "--cached", "--", *paths
      )
      raise IOError, "incremental index diff unavailable" unless status.success?

      changed = (committed.split("\0") + unstaged.split("\0") + staged.split("\0")).reject(&:empty?).uniq
      # Only paths the ordinary scan would admit; never expand the scope.
      allowed = full.to_set
      changed.select { |path| allowed.include?(path) }.sort
    end

    # Paths the scan measures by digest only, each with the reason it cannot
    # read the text. A row is a declaration in the tree, not a silent skip.
    def self.allowances(root)
      path = File.join(root, ALLOWANCES)
      return {} unless File.file?(path)

      rows = YAML.safe_load_file(path, aliases: false) || {}
      raise ArgumentError, "#{ALLOWANCES}: expected a mapping of path to reason" unless rows.is_a?(Hash)

      rows.to_h { |path_name, reason| [path_name.to_s, reason.to_s] }
    rescue Psych::SyntaxError => e
      raise ArgumentError, "#{ALLOWANCES}: #{e.message}"
    end

    def initialize(files, root:, removed: [], allowances: nil)
      @root = root
      @files = files
      @removed = removed
      @findings = []
      @skipped = {}
      @binaries = {}
      @detector_laws = {}
      @structure = {}
      @words = {}
      @allowances = allowances || self.class.allowances(root)
      @declared = {}
      # Host tools the scan does not own: named so "0 findings" is never silent
      # about a missing capability. Probes are observational only.
      @capability_skips = self.class.observe_capability_skips
    end

    def self.observe_capability_skips
      Capabilities.missing(Capabilities.names)
    rescue StandardError
      []
    end

    # Only path-and-content detectors may use a mission-local cache.
    # Readability and content identity are observed again on every scan.
    def run(laws = Law.all, cache: nil)
      @files.each do |path|
        full = File.join(@root, path)
        if @removed.include?(path) && !File.exist?(full) && !File.symlink?(full)
          cache&.delete(path)
          next # Receipt-backed absence, not an unscanned file.
        end
        text = readable(path)
        unless text
          cache&.delete(path)
          next
        end

        identity = [@root, Digest::SHA256.hexdigest(text), laws]
        observation = cache&.fetch(path, nil)
        unless observation && observation.first == identity
          applicable = laws.select { |law| law.applies?(path, text) }
          observation = [identity, applicable.map(&:principle).uniq.sort,
                         applicable.flat_map { |law| law.check(path, text) }, self.class.ruby_structure(path, text),
                         self.class.word_counts(text)]
          cache[path] = observation if cache
        end
        @detector_laws[path] = observation[1].dup
        @findings.concat(observation[2].map(&:dup))
        remember(path, identity[1], observation, text)
      end
      self
    end

    # What the architecture measure reads back, keyed to the bytes it saw.
    def remember(path, digest, observation, text)
      @structure[path] = [digest, observation[3]]
      @words[path] = [digest, observation[4] || self.class.word_counts(text)]
    end

    # Reobserve file identity even when reusing an existing detector result.
    # Equal diff statistics alone cannot establish unchanged source.
    def measure
      root = File.realpath(@root)
      bytes = 0
      identities = files.map do |path|
        full = File.join(root, path)
        resolved = File.file?(full) ? File.realpath(full) : nil
        # A skipped external target must not enter the convergence receipt.
        if resolved && resolved.start_with?("#{root}/")
          bytes += File.size(resolved)
          [path, Digest::SHA256.file(resolved).hexdigest]
        else
          [path, nil]
        end
      end
      # Do not attach a stale syntax observation to changed bytes.
      structure = identities.to_h.filter_map do |path, digest|
        observed = @structure[path]
        [path, observed.last] if observed && observed.first == digest && observed.last
      end.to_h
      words = identities.to_h.filter_map do |path, digest|
        observed = @words[path]
        [path, observed.last] if observed && observed.first == digest
      end.to_h
      { findings: findings.map(&:to_s).sort, identities: identities, bytes: bytes,
        architecture: self.class.architecture(identities).merge(self.class.dependency_structure(structure, identities, words)) }
    end

    # A directory this crowded is a lead for absorption: files join their
    # owner, or a front door names which to run. Framework layouts, data and
    # generated trees are conventional and exempt.
    DENSE_DIRECTORY = 50
    CONVENTIONAL_DIRECTORY = %r{(\A|/)(app/(models|controllers|views|jobs|helpers|mailers|channels)|db/migrate|test|fixtures|public|assets|locales|node_modules|vendor|data|images|demo_media|COUNCIL_LOGS)(/|\z)}

    # One inventory, derived from observed identities. Exact equality is a
    # lead, not permission to delete distinct assets, tests or aliases.
    def self.architecture(identities)
      paths = identities.filter_map { |path, digest| path if digest }.uniq.sort
      children = Hash.new { |hash, key| hash[key] = [] }
      paths.each do |path|
        parts = path.split("/")
        parts.each_index do |index|
          parent = parts.take(index).join("/")
          children[parent] << parts[index]
        end
      end
      directories = children.keys.reject(&:empty?).sort
      dense = directories.filter_map do |path|
        entries = children.fetch(path).uniq.size
        "#{path} (#{entries} entries)" if entries > DENSE_DIRECTORY && !CONVENTIONAL_DIRECTORY.match?(path)
      end
      duplicates = identities.select { |_, digest| digest }.group_by(&:last).values
                             .map { |entries| entries.map(&:first).uniq.sort }.select { |group| group.size > 1 }.sort
      {
        files: paths.size, directories: directories.size,
        depth: paths.map { |path| path.count("/") }.max || 0,
        single_child_directories: directories.select { |path| children.fetch(path).uniq.one? },
        dense_directories: dense,
        identical_content: duplicates
      }
    end

    # Only literal, unconditional top-level requires are observed here.
    # Dynamic Rails autoloading and conditional loads need semantic review.
    def self.ruby_structure(path, text)
      return unless path.end_with?(".rb") || %w[Gemfile Rakefile].include?(File.basename(path))

      syntax = Ripper.sexp(text)
      return { parsed: false, requires: [], late: [], methods: [], defs: [] } unless syntax

      declarations = false
      requires = []
      late = []
      syntax.fetch(1).each do |node|
        declarations ||= %i[class module def defs].include?(node.first)
        dependency = literal_require(node)
        next unless dependency

        requires << dependency if dependency.first == "require_relative"
        late << dependency if declarations
      end
      { parsed: true, requires: requires, late: late, methods: method_shapes(syntax), defs: method_defs(syntax) }
    end

    def self.literal_require(node)
      case node.first
      when :command
        token, args = node[1], node[2]
      when :method_add_arg
        return unless node.dig(1, 0) == :fcall && node.dig(2, 0) == :arg_paren

        token, args = node.dig(1, 1), node.dig(2, 1)
      else
        return
      end
      return unless token&.first == :@ident && %w[require require_relative].include?(token[1])
      return unless args&.first == :args_add_block && args[1].is_a?(Array) && args[1].one? && args[2] == false

      literal = args[1].first
      return unless literal.first == :string_literal && literal.dig(1, 0) == :string_content &&
                    literal[1].size == 2 && literal.dig(1, 1, 0) == :@tstring_content

      name = literal.dig(1, 1, 1)
      return if name.empty? || name.include?("\\") || name.start_with?("/")

      [token[1], name, token.dig(2, 0)]
    end

    # Compare implementation shapes, not names or source coordinates. Keep
    # argument names, literals, operators and control flow; no equivalence claim.
    # Tiny accessors and idiomatic one-liners are not useful clone candidates.
    def self.method_shapes(syntax)
      methods = []
      pending = [syntax]
      until pending.empty?
        node = pending.pop
        next unless node.is_a?(Array)

        pending.concat(node.select { |child| child.is_a?(Array) })
        next unless %i[def defs].include?(node.first)

        tokens = 0
        shape = normalize_syntax([node.first, node[-2], node[-1]]) { tokens += 1 }
        next if tokens < 12

        name = node[-3]
        methods << [Digest::SHA256.hexdigest(shape.inspect), name[2][0], name[1]]
      end
      methods.sort
    end

# Every named method definition, however small: [name, line].
def self.method_defs(syntax)
  defs = []
  pending = [syntax]
  until pending.empty?
    node = pending.pop
    next unless node.is_a?(Array)

    pending.concat(node.select { |child| child.is_a?(Array) })
    next unless %i[def defs].include?(node.first)

    name = node[-3]
    defs << [name[1], name[2][0]] if name.is_a?(Array) && name[1].is_a?(String)
  end
  defs.sort_by(&:last)
end

# Identifier occurrences in a file: code, strings, symbols and comments alike.
# A name that appears anywhere is mentioned; only a name that appears nowhere
# beyond its own definitions is a lead.
def self.word_counts(text)
  text.scan(/[A-Za-z_][A-Za-z0-9_]*[?!]?/).tally
end

# Named in no admitted file but where it is defined. Leads, not verdicts:
# a caller outside the admitted files, a framework hook or dynamic dispatch
# by a computed name can still reach one. Tests, framework entry points,
# operators and setters are not candidates.
UNREFERENCED_EXEMPT_PATH = %r{(?:\A|/)(?:test|spec|db|config)/|_test\.rb\z|/app/(?:controllers|jobs|mailers|helpers|channels)/|(?:\A|/)Rakefile\z|\.rake\z}
UNREFERENCED_EXEMPT_NAME = /\Atest_|\A(?:initialize|method_missing|respond_to_missing\?|call|each|to_s|to_str|to_h|to_a|to_proc|inspect|hash|eql\?|coerce|setup|teardown|perform|up|down|change)\z/
def self.unreferenced_methods(structure, words)
  defined = Hash.new(0)
  structure.each_value { |observed| Array(observed[:defs]).each { |name, _| defined[name] += 1 } }
  mentioned = Hash.new(0)
  words.each_value { |counts| counts.each { |name, count| mentioned[name] += count } }
  structure.flat_map do |path, observed|
    next [] if path.match?(UNREFERENCED_EXEMPT_PATH)

    Array(observed[:defs]).filter_map do |name, line|
      next unless name.match?(/\A[a-z_][A-Za-z0-9_]*[?!]?\z/) && !name.match?(UNREFERENCED_EXEMPT_NAME)

      [path, line, name] if mentioned[name] <= defined[name]
    end
  end.sort
end

    def self.normalize_syntax(node, &token)
      return node unless node.is_a?(Array)
      if node.first.is_a?(Symbol) && node.first.to_s.start_with?("@")
        token.call
        return node.take(2)
      end

      node.reject { |child| child == [:void_stmt] }.map { |child| normalize_syntax(child, &token) }
    end

    def self.method_clones(structure)
      shapes = Hash.new { |hash, key| hash[key] = [] }
      structure.each do |path, observed|
        Array(observed[:methods]).each { |digest, line, name| shapes[digest] << [path, line, name] }
      end
      shapes.values.select { |group| group.size > 1 }.map(&:sort).sort
    end

    def self.dependency_structure(structure, identities, words = {})
      inventory = identities.to_h
      missing = []
      edges = dependency_edges(structure, inventory, missing)
      graph = structure.keys.to_h { |path| [path, []] }
      edges.each { |from, to| (graph[from] ||= []) << to; graph[to] ||= [] }
      { local_dependencies: edges, dependency_cycles: dependency_cycles(graph), late_requires: late_requires(structure),
        method_clones: method_clones(structure), unreferenced_methods: unreferenced_methods(structure, words),
        missing_local_dependencies: missing.uniq.sort,
        unparsed_ruby: structure.reject { |_, observed| observed.fetch(:parsed) }.keys.sort }
    end

    def self.dependency_edges(structure, inventory, missing)
      structure.flat_map do |path, observed|
        observed.fetch(:requires).filter_map do |_, name, _|
          relative = Pathname.new(File.join(File.dirname(path), name)).cleanpath.to_s
          targets = [relative, "#{relative}.rb"]
          target = targets.find { |candidate| inventory[candidate] }
          if target
            [path, target]
          else
            targets.each { |candidate| missing << [path, candidate] if inventory.key?(candidate) }
            nil
          end
        end
      end.uniq.sort
    end

    # Read-only integration check for literal cross-owner loads affected by
    # this checkout's diff. No app boots, model context or repository writes.
    # Dynamic requires and non-Ruby contracts remain outside this evidence.
    def self.cross_tree_dependencies(root, trees, removed_paths: nil)
      head, changed, deleted, inventory = observed_changes(root, trees, removed_paths)
      identities, dependencies, checked, missing, skipped = audit_sources(root, inventory,
                                                                          deleted: deleted, removed_paths: removed_paths,
                                                                          trees: trees, changed: changed)
      verify_stable_observation(root, head: head, identities: identities, dependencies: dependencies, deleted: deleted)

      { head: head.strip, checked: checked, missing: missing.uniq.sort, skipped: skipped.uniq.sort,
        observed_sources: identities.sort.to_h, dependency_presence: dependencies.sort.to_h,
        scope: removed_paths ? "literal top-level Ruby callers of mission-owned removals" :
          "changed literal top-level cross-tree Ruby loads and references to removed paths" }
    end

    # Method under the review threshold; behavior unchanged; evidence: test_fix.
    def self.observed_changes(root, trees, removed_paths)
      root = File.realpath(root)
      head, status = Open3.capture2("git", "-C", root, "rev-parse", "HEAD")
      raise IOError, "integration HEAD unavailable" unless status.success?

      changed, status = Open3.capture2("git", "--literal-pathspecs", "-C", root, "diff", "--no-renames", "--name-only", "-z", "HEAD", "--", *trees)
      raise IOError, "integration diff unavailable" unless status.success?

      changed = changed.split("\0")
      added, status = Open3.capture2("git", "-C", root, "ls-files", "-o", "--exclude-standard", "-z", "--", *trees)
      raise IOError, "integration untracked inventory unavailable" unless status.success?

      changed |= added.split("\0")
      # Recovery supplies only journal-owned removals. Search every owner
      # for their callers, including callers outside the admitted scope.
      deleted = removed_paths || changed.reject { |path| File.file?(File.join(root, path)) }
      inventory = deleted.empty? ? changed : files(root, trees)
      [head, changed, deleted, inventory]
    end

    # Method under the review threshold; behavior unchanged; evidence: test_fix.
    def self.audit_sources(root, inventory, deleted:, removed_paths:, trees:, changed:)
      missing = []
      skipped = []
      identities = {}
      dependencies = {}
      checked = 0
      inventory.each do |path|
        next unless path.end_with?(".rb") || %w[Gemfile Rakefile].include?(File.basename(path))
        next if fixture?(path) || deleted.include?(path)

        syntax = read_source_syntax(root, path, identities: identities, skipped: skipped)
        next if syntax == :skipped || syntax == :ignored

        checked += audit_one_source(root, path, syntax: syntax, deleted: deleted, removed_paths: removed_paths,
                                    trees: trees, changed: changed, identities: identities,
                                    dependencies: dependencies, skipped: skipped, missing: missing)
      rescue SystemCallError
        skipped << path
      end
      [identities, dependencies, checked, missing, skipped]
    end

    # Method under the review threshold; behavior unchanged; evidence: test_fix.
    def self.read_source_syntax(root, path, identities:, skipped:)
      full = File.join(root, path)
      if !File.file?(full) || File.realpath(full) != full || File.size(full) > MAX_BYTES
        skipped << path
        return :skipped
      end
      source = File.binread(full).force_encoding(Encoding::UTF_8)
      identities[path] = Digest::SHA256.hexdigest(source)
      if source.valid_encoding?
        return :ignored unless source.include?("require_relative")

        syntax = Ripper.sexp(source)
        return syntax if syntax
      end
      skipped << path
      :skipped
    end

    # Method under the review threshold; behavior unchanged; evidence: test_fix.
    def self.audit_one_source(root, path, syntax:, deleted:, removed_paths:, trees:, changed:, identities:, dependencies:, skipped:, missing:)
      checked = 1
      syntax.fetch(1).each do |node|
        dependency = literal_require(node)
        next unless dependency && dependency.first == "require_relative"

        relative = Pathname.new(File.join(File.dirname(path), dependency[1])).cleanpath.to_s
        owner = relative.split("/").first
        next unless trees.include?(owner)
        next if !removed_paths && owner == path.split("/").first

        candidates = [relative, "#{relative}.rb"]
        affected = (candidates & deleted).any?
        next unless affected || (!removed_paths && changed.include?(path))
        candidates.each do |candidate|
          target = File.join(root, candidate)
          dependencies[candidate] = File.file?(target) && File.realpath(target) == target
        end
        next if candidates.any? { |candidate| dependencies.fetch(candidate) }

        missing << [path, relative]
      end
      checked
    rescue SystemCallError
      skipped << path
      checked
    end

    # Method under the review threshold; behavior unchanged; evidence: test_fix.
    def self.verify_stable_observation(root, head:, identities:, dependencies:, deleted:)
      final_head, status = Open3.capture2("git", "-C", root, "rev-parse", "HEAD")
      raise IOError, "integration HEAD changed" unless status.success? && final_head == head

      stable = identities.all? do |path, digest|
        full = File.join(root, path)
        File.file?(full) && File.realpath(full) == full && Digest::SHA256.file(full).hexdigest == digest
      end
      stable &&= dependencies.all? do |path, present|
        full = File.join(root, path)
        (File.file?(full) && File.realpath(full) == full) == present
      end
      stable &&= deleted.none? { |path| File.file?(File.join(root, path)) }
      raise IOError, "integration inputs changed during observation" unless stable
    end

    def self.dependency_cycles(graph)
      TSort.strongly_connected_components(graph.method(:each_key), ->(node, &block) { graph.fetch(node).each(&block) })
           .select { |group| group.size > 1 || graph.fetch(group.first).include?(group.first) }
           .map(&:sort).sort
    end

    def self.late_requires(structure)
      structure.flat_map do |path, observed|
        observed.fetch(:late).map { |kind, name, line| [path, line, kind, name] }
      end.sort
    end

    def self.architecture_counts(observation)
      counts = observation.transform_values { |value| value.is_a?(Array) ? value.size : value }
      counts.merge(duplicate_excess_paths: observation.fetch(:identical_content).sum { |group| group.size - 1 },
                   duplicate_excess_methods: Array(observation[:method_clones]).sum { |group| group.size - 1 })
    end

    # Six counterfactual repair strategies measured against the observed
    # architecture. Counts are leads, not verdicts: each candidate still needs
    # behavior proof and growth rejection before it lands.
    def self.architecture_survey(measure)
      architecture_counterfactual(measure).transform_values { |found| found.fetch(:count) }
    end

    # The same six strategies, each with the items it would remove, so the
    # next repair can act on a candidate rather than only a count.
    def self.architecture_counterfactual(measure)
      arch = measure.fetch(:architecture)
      inventory = measure.fetch(:identities).to_h
      files = inventory.keys
      local_deps = Array(arch[:local_dependencies])
      required_by = local_deps.each_with_object(Hash.new { |h, k| h[k] = [] }) do |(from, to), h|
        h[to] << from
      end
      identical = arch.fetch(:identical_content)
      duplicate_paths = identical.flat_map { |group| group.drop(1) }
      leaf_files = files.reject { |p| duplicate_paths.include?(p) }.select { |p| required_by[p].empty? }
      clones = Array(arch[:method_clones])
      clone_entries = clones.flat_map { |group| clone_names(group) }
      dead = Array(arch[:unreferenced_methods]).map { |path, line, name| "#{path}:#{line} #{name}" }
      { deletion: candidates(duplicate_paths + leaf_files + dead),
        absorption: candidates(arch.fetch(:single_child_directories) + Array(arch[:dense_directories])),
        derivation: candidates(local_deps.select { |_, target| inventory.key?(target) }.map { |from, to| "#{from} -> #{to}" }),
        inversion: candidates(clone_entries),
        reuse: candidates(identical.map { |group| group.join(" = ") } + clones.map { |group| clone_names(group).join(" = ") }),
        correction: candidates(Array(measure[:findings])) }
    end

    MAX_CANDIDATES = 12

    def self.candidates(items)
      names = Array(items).map(&:to_s).uniq.sort
      { count: names.size, items: names.first(MAX_CANDIDATES) }
    end

    def self.clone_names(group) = group.map { |path, line, name| "#{path}:#{line} #{name}" }

    private

    def readable(path)
      full = File.join(@root, path)
      return skip(path, FIXTURE_REASON) if self.class.fixture?(path)
      return skip(path, "missing or not a regular file") unless File.file?(full)
      return skip(path, "outside checkout") unless File.realpath(full).start_with?("#{File.realpath(@root)}/")
      if File.size(full) > MAX_BYTES
        probe = File.binread(full, PROBE_BYTES)
        return observe_binary(path, probe, full) if probe.include?("\0")
        return observe_declared(path, full) if @allowances.key?(path)

        return skip(path, "larger than #{MAX_BYTES} bytes")
      end

      bytes = File.binread(full)
      return observe_binary(path, bytes) if bytes.include?("\0")

      text = bytes.force_encoding(Encoding::UTF_8)
      text.valid_encoding? ? text : skip(path, "not valid UTF-8")
    rescue SystemCallError => e
      skip(path, "#{e.class}: #{e.message}")
    end

    # A binary is measured at the level a gate may measure it: its type, its
    # size and its digest. Its bytes are never parsed, and the summary says so
    # instead of leaving the file unmeasured.
    def observe_binary(path, bytes, full = nil)
      @binaries[path] = { type: self.class.binary_type(bytes),
                          bytes: full ? File.size(full) : bytes.bytesize,
                          sha256: full ? Digest::SHA256.file(full).hexdigest : Digest::SHA256.hexdigest(bytes) }
      nil
    end

    # An oversized text file the tree has declared unreadable is measured by
    # digest. The allowance names the reason; nothing is skipped silently.
    def observe_declared(path, full)
      @declared[path] = { type: "declared", bytes: File.size(full),
                          sha256: Digest::SHA256.file(full).hexdigest, reason: @allowances.fetch(path) }
      nil
    end

    BINARY_TYPES = [
      ["%PDF", "pdf"], ["\x89PNG", "png"], ["\xFF\xD8\xFF", "jpeg"], ["GIF8", "gif"],
      ["RIFF", "riff"], ["OggS", "ogg"], ["ID3", "mp3"], ["PK\x03\x04", "zip"],
      ["\x1F\x8B", "gzip"]
    ].freeze

    def self.binary_type(bytes)
      BINARY_TYPES.each { |magic, name| return name if bytes.start_with?(magic.b) }
      return "mp4" if bytes[4, 4] == "ftyp"
      return "mp3" if bytes.getbyte(0) == 0xFF && (bytes.getbyte(1).to_i & 0xE0) == 0xE0

      "binary"
    end

    def skip(path, reason)
      @skipped[path] = reason
      nil
    end
  end

  ROOT ||= File.expand_path("../..", __dir__)
end

require_relative "constitution"

module Master
  # Discovers refinement leads from observed source without changing it.
  #
  # A lead is a proposed improvement, not a finding: it names the source
  # location, the proposed change, the acceptance criterion and the evidence
  # still missing. Static detectors prove the observation; rendered, acoustic
  # or model judgement remains an evidence gap unless a native tool observed
  # it. Leads are advisory and never a reason to refuse or rewrite.
  class Refinements
    Dimension = Struct.new(:name, :question, keyword_init: true)
    Candidate = Struct.new(:id, :dimension, :path, :line, :kind, :source, :proposed,
                           :acceptance, :evidence, :confidence, :mechanism,
                           keyword_init: true) do
      def to_h
        { id:, dimension:, path:, line:, kind:, source:, proposed:, acceptance:,
          evidence:, confidence:, mechanism: }
      end

      def <=>(other)
        [RANK.fetch(dimension, 9), -CONFIDENCE_RANK.fetch(confidence, 0), path, line, id] <=>
          [RANK.fetch(other.dimension, 9), -CONFIDENCE_RANK.fetch(other.confidence, 0),
           other.path, other.line, other.id]
      end
    end

    DIMENSIONS = {
      correctness: "Does the change make behaviour, money, state or evidence more correct?",
      simplicity: "Can the same behaviour survive with less structure or duplicated meaning?",
      intelligence: "Does the change improve adaptation, routing, verification or judgement?",
      usability: "Can a real person complete the task with less effort, risk or confusion?",
      aesthetics: "Does the change improve perception without changing meaning or access?",
      performance: "Does the change reduce work, bytes or latency without harming quality?",
      domain_craftsmanship: "Does the change improve the discipline of the domain artifact?"
    }.freeze

    RANK = { correctness: 0, usability: 1, aesthetics: 2, performance: 3,
             simplicity: 4, intelligence: 5, domain_craftsmanship: 6 }.freeze
    CONFIDENCE_RANK = { "high" => 2, "medium" => 1, "low" => 0 }.freeze
    MAX_LEADS = 300
    CSS_DECLARATION = /(?<selector>[^{}]{0,300})\{(?<body>[^}]*)\}/m
    CSS_COMMENT = %r{/\*.*?\*/}m
    RESERVED_RECEIPT = /reserved:\s*container\b/
    RESERVED_IMAGE = /<(\w+)[^>]*\bclass="([^"]*)"[^>]*>((?:\s|<%[^>]*%>)*)<img\b/m
    MARKUP = %w[.html .htm .erb].freeze
    DECLARATION = /(?<property>[a-z-]+)\s*:\s*(?<value>[^;]+);/i

    class << self
      def discover(root:, paths: nil, limit: MAX_LEADS)
        new(root:, paths:).discover(limit)
      end

      def dimensions
        DIMENSIONS.map { |name, question| Dimension.new(name:, question:) }
      end
    end

    # A law fixture is written to be caught, so it is not a lead.
    def initialize(root:, paths: nil)
      @root = File.realpath(root)
      @files = Scan.files(@root, paths || ["."]).reject { |path| Scan.fixture?(path) }
      @scan = Scan.new(@files, root: @root).run
      admit_markup
    end

    def discover(limit = MAX_LEADS)
      candidates = []
      candidates.concat(simplicity_leads)
      candidates.concat(usability_leads)
      candidates.concat(aesthetics_leads)
      candidates.concat(performance_leads)
      candidates.uniq(&:id).sort.first(limit)
    end

    private

    # The CLI boots on hosts that cannot build the parser, so its absence is a
    # named gap in the leads rather than a load failure for every command.
    def admit_markup
      count = @files.count { |path| markup?(path) }
      require "nokogiri" if count.positive?
    rescue LoadError
      @files.reject! { |path| markup?(path) }
      Log.out("leads", "SKIPPED #{count} markup files; nokogiri unavailable")
    end

    def markup?(path) = path.end_with?(*MARKUP)

    def simplicity_leads
      architecture = @scan.measure.fetch(:architecture)
      identical_content_leads(architecture) + method_clone_leads(architecture)
    end

    def identical_content_leads(architecture)
      Array(architecture[:identical_content]).filter_map do |group|
        next if group.size < 2
        next if group.all? { |path| generated_projection?(path) }

        candidate(
          dimension: :simplicity, path: group.first, line: 1, kind: "identical_content",
          source: "byte-identical copies: #{group.join(', ')}",
          proposed: "Choose one canonical owner by call graph, migrations and generated projections; reroute or delete the rest only after proving no independent content.",
          acceptance: "Every caller, import, migration and generated projection resolves to the canonical owner; the full suite passes; no historical evidence is deleted.",
          evidence: "Digest equality only; callers and ownership are not traced.",
          confidence: "low", mechanism: "scan architecture"
        )
      end
    end

    # A projection is written by the constitution generator, so the generator
    # owns it; two projections that agree are that generator working.
    def generated_projection?(path)
      File.read(File.join(@root, path), 200).to_s.include?(Constitution::ENTRY_BEGIN)
    rescue SystemCallError
      false
    end

    def method_clone_leads(architecture)
      Array(architecture[:method_clones]).filter_map do |group|
        paths = group.map { |row| row.first }.uniq
        next if paths.size < 2

        candidate(
          dimension: :simplicity, path: paths.first, line: 1, kind: "method_clones",
          source: "matching nontrivial Ruby method shapes: #{paths.join(', ')}",
          proposed: "Compare the methods semantically; extract a shared implementation only when behaviour and edge cases match.",
          acceptance: "Differential tests cover both call paths and edge cases; extracted behaviour is unchanged; no unjustified growth.",
          evidence: "Shape similarity only; equivalence is not proven.",
          confidence: "low", mechanism: "scan architecture"
        )
      end
    end

    def usability_leads
      @files.filter_map do |path|
        text = read_text(path)
        next unless text

        usability_leads_for(path, text)
      end.flatten
    end

    def usability_leads_for(path, text)
      if markup?(path)
        html_usability(path, text)
      elsif path.end_with?(".css", ".scss", ".sass")
        css_usability(path, text)
      else
        []
      end
    end

    def aesthetics_leads
      leads = []
      @files.each do |path|
        text = read_text(path)
        next unless text

        leads.concat(css_aesthetics(path, text)) if path.end_with?(".css", ".scss", ".sass")
      end
      leads
    end

    def performance_leads
      leads = []
      @files.each do |path|
        text = read_text(path)
        next unless text

        if markup?(path)
          leads.concat(html_performance(path, text))
        elsif path.end_with?(".css", ".scss", ".sass")
          leads.concat(css_performance(path, text))
        end
      end
      leads
    end

    def html_usability(path, text)
      document = parse_document(text)
      label_ids = document.css("label[for]").filter_map { |label| label["for"] }.to_set
      heading_leads(path, text, document) + image_alt_leads(path, text, document) +
        control_leads(path, text, document, label_ids) + label_leads(path, text, document) +
        metadata_leads(path, text, document)
    end

    # UX082: a head that declares the same fact twice advertises conflicting
    # facts about itself; the four classic repeats are reported.
    REPEATED_METADATA = %w[description viewport title canonical].freeze

    def metadata_leads(path, text, document)
      head = document.at_css("head")
      return [] unless head

      counts = Hash.new(0)
      head.css("meta[name]").each { |meta| counts[meta["name"].to_s.downcase] += 1 }
      head.css("title").each { counts["title"] += 1 }
      head.css("link").each { |link| counts["canonical"] += 1 if link["rel"].to_s.downcase == "canonical" }
      REPEATED_METADATA.filter_map do |name|
        next unless counts[name] > 1

        candidate(
          dimension: :usability, path: path, line: [line_for_fragment(text, name), 1].max,
          kind: "repeated_metadata",
          source: "#{counts[name]} #{name} declarations in one head",
          proposed: "Keep one #{name} declaration; repeated head metadata makes the document advertise conflicting facts about itself.",
          acceptance: "The served document head carries exactly one #{name} and crawlers and browsers read a single unambiguous value.",
          evidence: "Static head only; template interpolation and served output are not observed.",
          confidence: "high", mechanism: "nokogiri head"
        )
      end
    end

    # UX085: an aligned field label names exactly one control — either it
    # points at the control's id or it wraps the control. A label that does
    # neither reads text that belongs to no field.
    def label_leads(path, text, document)
      return [] if path.end_with?(".erb")

      named = document.css("input, select, textarea, button, meter, output, progress").filter_map { |control| control["id"] }.to_set
      document.css("label").filter_map do |label|
        target = label["for"]
        next if target && named.include?(target)
        next if target.nil? && label.css("input, select, textarea, button, meter, output, progress").any?

        candidate(
          dimension: :usability, path: path, line: line_for(text, label),
          kind: "dangling_label_for",
          source: target ? "label for=#{target} names no control in this document" : "label wraps no form control and names none",
          proposed: "Point the label at its control's id or wrap the control inside the label, so every field reads one aligned name.",
          acceptance: "Clicking the label focuses the field and the accessibility tree pairs each label with exactly one control.",
          evidence: "Static DOM of this document only; rendered geometry, click routing and split partials are not observed.",
          confidence: "medium", mechanism: "nokogiri a11y"
        )
      end
    end

    def heading_leads(path, text, document)
      leads = []
      previous = nil
      document.css("h1, h2, h3, h4, h5, h6").each do |heading|
        level = heading.name.delete("h").to_i
        if previous && level > previous + 1
          leads << candidate(
            dimension: :usability, path: path, line: line_for(text, heading),
            kind: "heading_skip",
            source: "heading jumps from h#{previous} to h#{level}",
            proposed: "Restore a logical heading order or use a non-heading style hook for the skipped level.",
            acceptance: "Screen-reader heading outline and keyboard navigation show one logical level sequence; visual hierarchy is preserved.",
            evidence: "Source outline only; rendered document and accessibility tree not observed.",
            confidence: "medium", mechanism: "nokogiri outline"
          )
        end
        previous = level
      end
      leads
    end

    def image_alt_leads(path, text, document)
      document.css("img").filter_map do |image|
        next if image.attribute("alt")

        candidate(
          dimension: :usability, path: path, line: line_for(text, image),
          kind: "image_missing_alt",
          source: "image without an alt attribute",
          proposed: "Add a descriptive alt, or alt=\"\" only when the image is genuinely decorative and the adjacent text carries the meaning.",
          acceptance: "Screen-reader and 200% zoom review confirms the alternative or decorative role; no meaning is lost.",
          evidence: "Attribute absence only; image purpose and adjacent text not judged.",
          confidence: "high", mechanism: "nokogiri a11y"
        )
      end
    end

    def control_leads(path, text, document, label_ids)
      return [] if path.end_with?(".erb")

      document.css("button, a, input, select, textarea").filter_map do |control|
        next if control.name == "input" && control["type"] == "hidden"
        next if accessible_name?(control, label_ids)

        candidate(
          dimension: :usability, path: path, line: line_for(text, control),
          kind: "control_no_accessible_name",
          source: "#{control.name} without text, aria-label, aria-labelledby or title",
          proposed: "Add an accessible label or visually hidden text that names the control's action.",
          acceptance: "Accessibility tree exposes a persistent name; keyboard and screen-reader review confirms the action.",
          evidence: "Static DOM only; rendered name computation and interaction not observed.",
          confidence: "medium", mechanism: "nokogiri a11y"
        )
      end
    end

    def html_performance(path, text)
      document = parse_document(text)
      missing_dimension_leads(path, text, document) + oversized_image_leads(path, text, document) +
        embed_dimension_leads(path, text, document)
    end

    # UX087: an embed that loads late shifts everything under it unless its
    # box is reserved before it arrives. A stylesheet (global or the
    # document's own inline block) that gives the embed's class or id an
    # aspect-ratio, a fixed position or an explicit height reserves the box.
    def embed_dimension_leads(path, text, document)
      inline = document.css("style").map(&:text).join(" ")
      reservations = stylesheet_declarations + inline.to_s.gsub(CSS_COMMENT, " ").scan(CSS_DECLARATION)
      document.css("iframe").filter_map do |embed|
        next if embed.attribute("width") || embed.attribute("height")
        next if embed_reservation_declared?(embed, reservations)

        candidate(
          dimension: :usability, path: path, line: line_for(text, embed),
          kind: "embed_missing_dimensions",
          source: "iframe without width/height attributes",
          proposed: "Add intrinsic dimensions or an aspect-ratio reservation so the surrounding layout stays put while the embed loads.",
          acceptance: "Mobile and desktop capture shows the surrounding content holding its position from first paint through embed load.",
          evidence: "Attribute absence and declared reservations only; rendered layout and cumulative shift not measured.",
          confidence: "medium", mechanism: "nokogiri layout"
        )
      end
    end

    def embed_reservation_declared?(embed, reservations)
      names = embed["class"].to_s.split + embed.parent&.[]("class").to_s.split + [embed["id"]].compact
      return false if names.empty?

      names.any? do |name|
        reservations.any? do |selector, body|
          (selector.include?(".#{name}") || selector.include?("##{name}")) &&
            body.match?(/aspect-ratio\s*:|position\s*:\s*fixed|height\s*:\s*(?!auto)/)
        end
      end
    end

    def missing_dimension_leads(path, text, document)
      document.css("img").filter_map do |image|
        next if image.attribute("width") || image.attribute("height")
        next if reserved_container?(text, image)

        candidate(
          dimension: :performance, path: path, line: line_for(text, image),
          kind: "image_missing_dimensions",
          source: "image without width/height attributes",
          proposed: "Add intrinsic dimensions or an aspect-ratio reservation so the layout cannot shift before the image loads.",
          acceptance: "Mobile and desktop capture shows zero layout shift on first paint; image still scales within its container.",
          evidence: "Attribute absence only; rendered layout and cumulative shift not measured.",
          confidence: "medium", mechanism: "nokogiri performance"
        )
      end
    end

    # An image inside a container that reserves its box cannot shift layout,
    # and a receipt above the image records that. The parsed document has its
    # ERB comments scrubbed away, so the receipt is read from the source: a
    # container element, then receipts and control tags, then the image. The
    # container's own class must carry the aspect-ratio declaration, so a stale
    # receipt still reports the lead.
    def reserved_container?(text, image)
      classes = image.parent ? image.parent["class"].to_s.split : []
      return false if classes.empty?

      (classes & reserved_containers(text)).any? { |name| reservation_declared?(name) }
    end

    def reserved_containers(text)
      text.scan(RESERVED_IMAGE).filter_map do |_tag, classes, gap|
        classes if RESERVED_RECEIPT.match?(gap)
      end.flat_map(&:split).uniq
    end

    def reservation_declared?(class_name)
      stylesheet_declarations.any? do |selector, body|
        selector.include?(".#{class_name}") && body.match?(/aspect-ratio\s*:/)
      end
    end

    def stylesheet_declarations
      @stylesheet_declarations ||= @files.select { |path| path.match?(/\.(?:css|scss|sass)\z/) }.flat_map do |path|
        text = read_text(path).to_s.gsub(CSS_COMMENT, " ")
        text.scan(CSS_DECLARATION).map { |selector, body| [selector.to_s, body.to_s] }
      end
    end

    def oversized_image_leads(path, text, document)
      document.css("img").filter_map do |image|
        source = image["src"]
        next if source.nil? || source.start_with?("data:", "http://", "https://", "//")

        local = source.gsub(/<%=.*?%>/, "")
        next if local.empty? || local.include?("<") || local.include?(">")

        full = File.expand_path(local, File.join(@root, File.dirname(path)))
        next unless File.file?(full)

        size = File.size(full)
        next if size < 250 * 1024
        next if File.extname(full).downcase == ".svg"
        next if image.attribute("srcset") || image.attribute("sizes")

        candidate(
          dimension: :performance, path: path, line: line_for(text, image),
          kind: "image_oversized_without_variants",
          source: "#{File.basename(full)} is #{size} bytes with no srcset/sizes",
          proposed: "Serve appropriately sized responsive variants and let srcset/sizes select them.",
          acceptance: "Throttled mobile and desktop transfers use an appropriate variant; decoded pixels and layout are preserved.",
          evidence: "File size only; browser selection and actual transfer not measured.",
          confidence: "medium", mechanism: "source size"
        )
      end
    end

    def css_usability(path, text)
      focus_leads(path, text) + type_leads(path, text) + animation_leads(path, text)
    end

    # UX088: motion must end for visitors who ask for stillness. An infinite
    # animation in a stylesheet without any prefers-reduced-motion rule is
    # reported; a guarded file is left alone.
    def animation_leads(path, text)
      return [] if text.match?(/prefers-reduced-motion/i)

      text.scan(CSS_DECLARATION).filter_map do |selector, body|
        next if selector.nil? || selector.strip.empty?
        next unless body.match?(/animation(?:-iteration-count)?\s*:[^;]*\binfinite\b/i)

        line = line_for_fragment(text, selector)
        candidate(
          dimension: :usability, path: path, line: line.zero? ? 1 : line,
          kind: "unbounded_animation",
          source: "infinite animation on #{css_selector_text(selector)}",
          proposed: "Bound the animation's iterations or add a @media (prefers-reduced-motion: reduce) rule that stops it, so motion ends for visitors who ask for stillness.",
          acceptance: "Under prefers-reduced-motion the element stays still; with motion allowed the animation has a finite iteration count or an explicit bound.",
          evidence: "Declaration and file-wide guard only; inherited animations, keyframe contents and rendering are not observed.",
          confidence: "medium", mechanism: "css animation scan"
        )
      end
    end

    def focus_leads(path, text)
      text.scan(CSS_DECLARATION).filter_map do |selector, body|
        next if selector.nil? || selector.strip.empty?
        next unless body.match?(/outline\s*:\s*(?:none|0)\s*;/i)
        next if text.match?(/:focus-visible|:focus\b/)

        line = line_for_fragment(text, selector)
        candidate(
          dimension: :usability, path: path, line: line.zero? ? 1 : line,
          kind: "focus_outline_removed",
          source: "outline removed near #{css_selector_text(selector)}",
          proposed: "Replace the removed outline with a visible focus indicator that preserves contrast and does not rely on colour alone.",
          acceptance: "Keyboard-only review shows a clear focus ring on every interactive state at 320, 768 and 1280 widths; contrast is measurable.",
          evidence: "Selector and declaration only; focus states and rendering not observed.",
          confidence: "medium", mechanism: "css focus"
        )
      end
    end

    def type_leads(path, text)
      leads = []
      text.scan(CSS_DECLARATION) do |selector, body|
        next if selector.nil? || selector.strip.empty?

        body.scan(DECLARATION) do |property, value|
          next unless property.downcase == "font-size"

          size = parse_px(value)
          next unless size && size < 12

          leads << candidate(
            dimension: :usability, path: path, line: line_for_declaration(text, property, value),
            kind: "text_below_12px",
            source: "#{property}: #{value.strip} in #{css_selector_text(selector)}",
            proposed: "Raise the size to at least 12 px, or justify a smaller size only for non-text metadata with a rendered readability check.",
            acceptance: "Rendered text is legible at 320 px and in the actual language/weight; no overlap or clipping.",
            evidence: "Declared value only; rendering and actual root font size not observed.",
            confidence: "medium", mechanism: "css type"
          )
        end
      end
      leads
    end

    def import_defect(path, text, match)
      return "stylesheet @import serializes the cascade at build/load time" if path.match?(/\.s[ac]ss\z/)

      urls = text.scan(/@import\s+(?:url\()?["']?([^"')\s;]+)/i).flatten
      repeated = urls.tally.find { |_url, count| count > 1 }
      return "@import repeats #{repeated.first}" if repeated
      return "@import follows a rule, so the browser drops it" if text[0, match.begin(0)].include?("{")

      nil
    end

    def css_aesthetics(path, text)
      leads = []
      text.scan(CSS_DECLARATION) do |selector, body|
        next if selector.nil? || selector.strip.empty?

        body.scan(DECLARATION) do |property, value|
          next unless property.downcase == "line-height"

          leading = parse_number(value)
          next unless leading && leading < 1.25
          next unless running_text_selector?(selector)

          leads << candidate(
            dimension: :usability, path: path, line: line_for_declaration(text, property, value),
            kind: "tight_body_leading",
            source: "line-height: #{value.strip} in running-text selector #{css_selector_text(selector)}",
            proposed: "Use a 1.4–1.6 leading for running text, retaining single leading for labels, buttons and headings.",
            acceptance: "Line boxes and paragraph rhythm are measured at 320/768/1280; no overlapping lines or excessive gaps; Norwegian and English wraps are checked.",
            evidence: "Declaration and selector only; actual line boxes and wrap points not observed.",
            confidence: "medium", mechanism: "css type"
          )
        end
      end
      contrast_leads(path, text).each { |lead| leads << lead }
      leads
    end

    def contrast_leads(path, text)
      leads = []
      text.scan(CSS_DECLARATION) do |selector, body|
        colour = parse_colour(body.match(/color\s*:\s*([^;]+);/i)&.captures&.first)
        background = parse_colour(body.match(/background-color\s*:\s*([^;]+);/i)&.captures&.first)
        next unless colour && background

        ratio = contrast_ratio(colour, background)
        next unless ratio && ratio < 4.5

        leads << candidate(
          dimension: :usability, path: path, line: [line_for_fragment(text, selector), 1].max,
          kind: "low_text_contrast",
          source: "literal #{format_colour(colour)} on #{format_colour(background)} gives #{format("%.2f", ratio)}:1",
          proposed: "Raise contrast to at least 4.5:1 for normal text (3:1 for large text) by adjusting the pair, not by removing the state.",
          acceptance: "Rendered normal and large text, every state (hover, focus, disabled, dark/light) meets the required ratio; no colour-only meaning.",
          evidence: "Literal same-block pair only; inheritance, opacity, overlays, images and variables are unobserved.",
          confidence: "low", mechanism: "css contrast"
        )
      end
      leads
    end

    # A plain .css file has no @use, so a leading @import is the only way it can
    # compose a stylesheet and the module advice does not apply. There, only a
    # repeated URL or an import the browser drops is reported.
    def css_performance(path, text)
      plain = text.to_s.gsub(CSS_COMMENT, " ")
      match = plain.match(/@import\b/i)
      return [] unless match

      source = import_defect(path, plain, match)
      return [] unless source

      [candidate(
        dimension: :performance, path: path, line: plain[0, match.begin(0)].count("\n") + 1,
        kind: "css_import_chain",
        source: source,
        proposed: "Convert @import to @use/@forward where the module system applies, or load the resource once with an explicit link/preload.",
        acceptance: "Build succeeds with identical cascade; render and request/byte budgets are measured before and after.",
        evidence: "Import presence only; build output and network sequence not measured.",
        confidence: "medium", mechanism: "css import"
      )]
    end

    def candidate(**attributes)
      attributes[:evidence] ||= "not observed"
      attributes[:confidence] ||= "low"
      attributes[:mechanism] ||= "static"
      attributes[:id] ||= Digest::SHA256.hexdigest(
        [attributes[:dimension], attributes[:path], attributes[:line], attributes[:kind]].join("\0")
      )[0, 12]
      Candidate.new(**attributes)
    end

    def scrub_erb(text)
      text.gsub(/<%#.*?%>/m, " ")
          .gsub(/<%[-=]*.*?%>/m, " ")
    end

    def parse_document(text)
      fragment = scrub_erb(text)
      return Nokogiri::HTML5(fragment) if defined?(Nokogiri::HTML5)

      Nokogiri::HTML(fragment)
    rescue StandardError
      Nokogiri::HTML.fragment(text)
    end

    def accessible_name?(element, label_ids)
      return true if element["aria-label"] && !element["aria-label"].strip.empty?
      return true if element["aria-labelledby"] && !element["aria-labelledby"].strip.empty?
      return true if element["title"] && !element["title"].strip.empty?
      return true if element.ancestors("label").any?
      return true if element["id"] && label_ids.include?(element["id"])

      text = element.text
      text += element.css("img, svg[aria-label], svg title, svg desc").map do |media|
        media["alt"] || media["aria-label"] || media.text
      end.join
      !text.strip.empty?
    end

    # The captured selector carries any comment sitting between the previous
    # rule and this one, and a group speaks through its last compound. Judge
    # that subject, so a heading, label or control keeps single leading.
    def running_text_selector?(selector)
      selector.to_s.gsub(CSS_COMMENT, " ").split(",").any? do |part|
        running_text_subject?(part.split(/[\s>+~]+/).reject(&:empty?).last.to_s.downcase)
      end
    end

    def running_text_subject?(subject)
      return false if subject.match?(/\A(?:h[1-6]|button|label|input|select|textarea|legend|summary)\b/)
      return false if subject.match?(/(?:^|[-_])(?:title|heading|display|btn|button|label|tab|chip|badge|trigger)\z/)
      return true if subject.match?(/\b(?:body|p|li|dd|dt|blockquote|span|a|div)\b/)

      subject.match?(/(?:text|prose|paragraph|copy|body|content|lead)/)
    end

    def css_selector_text(selector)
      selector.to_s.gsub(CSS_COMMENT, " ").lines.map(&:strip).reject(&:empty?).last.to_s[0, 80]
    end

    def parse_px(value)
      match = value.to_s.strip.match(/\A(-?\d+(?:\.\d+)?)px\z/)
      match && match[1].to_f
    end

    def parse_number(value)
      match = value.to_s.strip.match(/\A(-?\d+(?:\.\d+)?)\z/)
      match && match[1].to_f
    end

    def parse_colour(value)
      return nil if value.nil?

      value = value.strip
      if (match = value.match(/\A#(?<hex>[0-9a-f]{3}|[0-9a-f]{6}|[0-9a-f]{8})\z/i))
        hex = match[:hex]
        hex = hex.chars.map { |char| char * 2 }.join if hex.length == 3
        return [hex[0, 2], hex[2, 2], hex[4, 2]].map { |byte| byte.to_i(16) }
      end

      if (match = value.match(/\Argba?\(([^)]+)\)\z/i))
        channels = match[1].split(/[,\s\/]+/).reject(&:empty?).first(3).map(&:to_f)
        return channels if channels.size == 3 && channels.all? { |channel| channel.between?(0, 255) }
      end

      nil
    end

    def contrast_ratio(foreground, background)
      lighter = [relative_luminance(foreground), relative_luminance(background)].max
      darker = [relative_luminance(foreground), relative_luminance(background)].min
      (lighter + 0.05) / (darker + 0.05)
    end

    def relative_luminance(colour)
      [0, 1, 2].sum do |index|
        channel = colour[index] / 255.0
        adjusted = channel <= 0.04045 ? channel / 12.92 : ((channel + 0.055) / 1.055)**2.4
        [0.2126, 0.7152, 0.0722][index] * adjusted
      end
    end

    def format_colour(colour)
      format("#%02x%02x%02x", *colour)
    end

    def line_for(text, node)
      return node.line if node.respond_to?(:line) && node.line&.positive?
      fragment = node.attribute("class") || node.attribute("id") || node.name
      line = line_for_fragment(text, fragment.to_s)
      line.zero? ? 1 : line
    rescue StandardError
      1
    end

    def line_for_fragment(text, fragment)
      return 0 if fragment.nil? || fragment.strip.empty?

      position = text.index(fragment.strip[0, 120])
      position ? text[0, position].count("\n") + 1 : 0
    end

    def line_for_declaration(text, property, value)
      needle = "#{property}: #{value.to_s.strip}"
      position = text.index(needle)
      position ? text[0, position].count("\n") + 1 : 1
    end

    def read_text(path)
      full = File.join(@root, path)
      return nil unless File.file?(full)
      return nil if File.size(full) > 1_000_000

      File.read(full, encoding: "UTF-8")
    rescue SystemCallError, IOError
      nil
    end
  end

  # Inference-time reasoning strategies: the cognitive-architecture checklist
  # (best-of-N, tree and graph of thoughts, self-consistency, mixture of
  # agents, reflexion, self-refine, ReAct, deterministic execution, chain of
  # verification, counterexamples, circular reasoning, step-back, analogical,
  # counterfactual, process supervision, adaptive test-time compute, and
  # evidence-based routing) as small Ruby
  # orchestrations over any provider-like object that answers
  # `chat(system:, history:, tools:)`.
  #
  # Discipline this module keeps:
  # - Composition only. No framework, no dependency, no network of its own.
  # - Bounded. Every strategy takes a call budget and raises
  #   BudgetExceeded before it spends one call past it.
  # - Receipted. Every model call and every deterministic step is recorded
  #   as a Step with a content digest, so a strategy run is evidence, not
  #   opinion (the constitution's rule: verified execution over model claims).
  # - No duplication. Where MASTER already carries a technique the registry
  #   names the carrier instead of reimplementing it: ReAct is Agent,
  #   deterministic reasoning is the law/checks suite, evidence-based routing
  #   is ModelPool plus ModelProbe, candidate qualification is the Council.
  module Reasoning
    BudgetExceeded = Class.new(StandardError)

    Step = Struct.new(:role, :label, :digest, :ok, keyword_init: true) do
      def to_h
        { role: role, label: label, digest: digest, ok: ok }
      end
    end

    Result = Struct.new(:strategy, :answer, :verdict, :steps, :meta, keyword_init: true) do
      def ok? = verdict == :pass
    end

    # Transport wrapper: counts calls, records receipts, enforces the budget.
    # Works with the real Provider (chat returns a hash with "content") and
    # with test stubs that return plain strings.
    class Runner
      attr_reader :steps, :calls

      def initialize(provider:, budget:, io: nil)
        @provider = provider
        @budget = budget
        @calls = 0
        @steps = []
        @io = io
      end

      def chat(system:, history: [], label: nil)
        raise BudgetExceeded, "budget #{@budget} exhausted after #{@calls} calls" if @calls >= @budget

        @calls += 1
        raw = @provider.chat(system: system, history: history, tools: [])
        text = extract_text(raw)
        record(role: :model, label: label || "call #{@calls}", text: text, ok: !text.to_s.empty?)
        text
      end

      def record(role:, label:, text: nil, ok: true)
        step = Step.new(role: role, label: label, digest: digest_of(text), ok: ok)
        @steps << step
        step
      end

      def spent? = @calls.positive?

      private

      def extract_text(raw)
        case raw
        when Hash then raw[:text] || raw["text"] || raw["content"] || raw[:content] || ""
        when String then raw
        else raw.to_s
        end
      end

      def digest_of(text)
        Digest::SHA256.hexdigest(text.to_s)[0, 16]
      end
    end

    # Strategy registry. Each entry: proc receiving (runner, task, opts)
    # and returning a Result. Carried techniques resolve to their carrier
    # and are executed by it, not here.
    module_function

    def registry
      {
        **%i[best_of_n tree_of_thoughts graph_of_thoughts self_consistency mixture_of_agents reflexion self_refine].to_h { |name| [name, native_entry(name)] },
        react: {
          kind: :carried,
          carrier: "MASTER/lib/master/agent.rb",
          note: "the tool-call loop with receipts and step budgets"
        },
        **%i[deterministic chain_of_verification counterexamples circular_reasoning step_back analogical counterfactual
           process_supervision adaptive_compute].to_h { |name| [name, native_entry(name)] },
        route: {
          kind: :native,
          run: ->(_runner, task, opts) { route(task, **opts) }
        }
      }
    end

    # One native entry per technique, so the table above reads as names
    # rather than a screen of identical lambdas.
    def native_entry(handler)
      { kind: :native, run: ->(runner, task, opts) { send(handler, runner, task, **opts) } }
    end

    def native_strategies = registry.select { |_, s| s[:kind] == :native }

    def carried_strategies = registry.select { |_, s| s[:kind] == :carried }

    def run(strategy, provider:, task:, budget: 24, **opts)
      entry = registry.fetch(strategy) { raise ArgumentError, "unknown strategy #{strategy}" }
      if entry[:kind] == :carried
        raise ArgumentError,
              "#{strategy} is carried by #{entry[:carrier]}; execute it there"
      end

      runner = Runner.new(provider: provider, budget: budget)
      entry[:run].call(runner, task, opts).tap do |result|
        result.steps.concat(runner.steps)
      end
    end

    SYSTEM = "You are a careful reasoning assistant. Be concise and concrete."

    # 1. Best-of-N: n independent drafts, one judge picks a winner with a
    # stated reason. Independence comes from separate histories; the judge
    # sees the candidate set only.
    def best_of_n(runner, task, n: 3, judge: true)
      candidates = Array.new(n) do |i|
        runner.chat(system: SYSTEM, label: "candidate #{i + 1}",
                    history: [{ role: "user", content: "#{task}\n\nIndependent attempt #{i + 1} of #{n}. Give your best answer." }])
      end
      ranked = candidates.each_with_index.map { |text, i| { index: i + 1, text: text } }
      if judge && candidates.uniq.size > 1
        ballot = runner.chat(
          system: SYSTEM, label: "judge",
          history: [{ role: "user", content: "Task: #{task}\n\nCandidates:\n#{candidates.each_with_index.map { |c, i| "[#{i + 1}] #{c}" }.join("\n\n")}\n\nReply with the number of the strongest candidate, then one line why." }]
        )
        pick = ballot.to_s.strip[/\A\*{0,2}(\d+)/, 1].to_i
        winner = ranked[pick - 1] || ranked.first
        Result.new(strategy: :best_of_n, answer: winner[:text], verdict: :pass,
                   steps: [], meta: { n: n, judge_ballot: ballot, winner_index: winner[:index] })
      else
        Result.new(strategy: :best_of_n, answer: candidates.first, verdict: :pass,
                   steps: [], meta: { n: n, judge_ballot: nil, winner_index: 1 })
      end
    end

    # 2. Tree of Thoughts: breadth k thoughts per depth, each scored, only
    # the best b survive to the next depth; returns the best root-to-leaf
    # path. Pruning is the point: the budget stays bounded while the search
    # is not linear.
    def tree_of_thoughts(runner, task, breadth: 3, depth: 2, keep: 1)
      frontier = [{ path: [], text: task }]
      best_leaf = nil
      depth.times do |d|
        frontier = score_thoughts(runner, task, tot_branches(runner, task, frontier, d, breadth), d).first(keep)
        best_leaf = frontier.first
      end
      answer = if best_leaf
                 runner.chat(system: SYSTEM, label: "final answer",
                             history: [{ role: "user", content: "Task: #{task}\n\nChosen reasoning path:\n#{best_leaf[:path].join("\n")}\n\nGive the final answer." }])
               end
      Result.new(strategy: :tree_of_thoughts, answer: answer, verdict: :pass,
                 steps: [], meta: { breadth: breadth, depth: depth, keep: keep,
                                    path: best_leaf&.fetch(:path), score: best_leaf&.fetch(:score) })
    end

    def tot_branches(runner, task, frontier, depth_index, breadth)
      frontier.flat_map do |node|
        Array.new(breadth) do |b|
          thought = runner.chat(
            system: SYSTEM, label: "depth #{depth_index + 1} branch #{b + 1}",
            history: [{ role: "user", content: "Task: #{task}\n\nReasoning so far:\n#{node[:path].join("\n")}\n\nPropose the next intermediate reasoning step." }]
          )
          { path: node[:path] + [thought], text: thought, parent: node }
        end
      end
    end

    def score_thoughts(runner, task, branches, depth_index)
      branches.each_with_index.map do |br, i|
        score = runner.chat(
          system: SYSTEM, label: "score depth #{depth_index + 1} branch #{i + 1}",
          history: [{ role: "user", content: "Task: #{task}\n\nStep under review:\n#{br[:text]}\n\nScore promise 1-10. Reply with the number only." }]
        )
        { path: br[:path], text: br[:text], score: score.to_s.strip[/\d+/].to_i }
      end.sort_by { |s| -s[:score] }
    end

    # 3. Graph of Thoughts: n initial thought nodes, then aggregation rounds
    # that merge two nodes into one synthesized node until a single root
    # remains. The rounds are Ruby-side bookkeeping; the merges are model
    # calls, so the graph stays bounded by construction.
    def graph_of_thoughts(runner, task, nodes: 4)
      graph = Array.new(nodes) do |i|
        text = runner.chat(system: SYSTEM, label: "node #{i + 1}",
                           history: [{ role: "user", content: "#{task}\n\nProvide one distinct partial solution or insight." }])
        { id: i + 1, text: text }
      end
      edges = []
      round = 0
      while graph.size > 1 && round < nodes
        round += 1
        graph, merge_edges = got_merge_round(runner, task, graph, round)
        edges.concat(merge_edges)
      end
      Result.new(strategy: :graph_of_thoughts, answer: graph.first[:text], verdict: :pass,
                 steps: [], meta: { initial_nodes: nodes, edges: edges, rounds: round })
    end

    def got_merge_round(runner, task, graph, round)
      merged = []
      edges = []
      graph.each_slice(2) do |pair|
        if pair.size == 2
          text = runner.chat(
            system: SYSTEM, label: "merge round #{round}",
            history: [{ role: "user", content: "Task: #{task}\n\nMerge these two partial solutions into one stronger solution:\n\nA: #{pair[0][:text]}\n\nB: #{pair[1][:text]}" }]
          )
          merged << { id: "#{round}-#{merged.size + 1}", text: text }
          edges << [pair[0][:id], pair[1][:id], merged.last[:id]]
        else
          merged << pair.first
        end
      end
      [merged, edges]
    end

    # 4. Self-consistency: n independent samples, Ruby-side normalization,
    # majority vote. The distribution is the result, not just the winner.
    def self_consistency(runner, task, n: 5)
      samples = Array.new(n) do |i|
        runner.chat(system: SYSTEM, label: "sample #{i + 1}",
                    history: [{ role: "user", content: "#{task}\n\nAnswer. End your reply with 'FINAL: <answer>'." }])
      end
      finals = samples.map { |s| normalize_answer(extract_final(s)) }
      tally = finals.tally
      winner, votes = tally.max_by { |_, c| c }
      Result.new(strategy: :self_consistency, answer: winner, verdict: :pass,
                 steps: [], meta: { n: n, tally: tally, votes: votes,
                                    agreement: votes.fdiv(n).round(3), samples: finals })
    end

    # 5. Mixture of Agents: n proposer lenses then one aggregator. Carrier
    # note: production deliberation uses Master::Council with its persona
    # roster; this native form exists for ad-hoc lens sets.
    def mixture_of_agents(runner, task, lenses: 3, lens_prompts: nil)
      prompts = lens_prompts || Array.new(lenses) { |i| "Lens #{i + 1}: attack the task from a distinct discipline." }
      proposals = prompts.each_with_index.map do |lens, i|
        runner.chat(system: "#{SYSTEM} #{lens}", label: "proposer #{i + 1}",
                    history: [{ role: "user", content: task }])
      end
      aggregate = runner.chat(
        system: SYSTEM, label: "aggregator",
        history: [{ role: "user", content: "Task: #{task}\n\nProposals:\n#{proposals.each_with_index.map { |p, i| "[#{i + 1}] #{p}" }.join("\n\n")}\n\nSynthesize one answer that keeps each proposal's strongest element." }]
      )
      Result.new(strategy: :mixture_of_agents, answer: aggregate, verdict: :pass,
                 steps: [], meta: { proposers: prompts.size })
    end

    # 6. Reflexion: actor, evaluator, and a failure memory that persists
    # across runs through `store` (anything responding to [] / []=; pass a
    # ReflexionMemory for file-backed persistence). Each failed trial adds a
    # reflection; the next trial conditions on the reflections.
    def reflexion(runner, task, max_trials: 3, evaluator: nil, store: nil, key: nil)
      reflections = store && key ? store[key].to_a.dup : []
      trials = []
      verdict = :fail
      (1..max_trials).each do |trial|
        attempt = runner.chat(
          system: SYSTEM, label: "actor trial #{trial}",
          history: [{ role: "user", content: "Task: #{task}\n\n#{reflections.empty? ? '' : "Lessons from earlier failed attempts:\n#{reflections.map { |r| "- #{r}" }.join("\n")}\n\n"}Give your best solution." }]
        )
        evaluation = evaluator ? evaluator.call(attempt) : evaluate_reply(runner, task, attempt, trial)
        trials << { trial: trial, attempt: attempt, evaluation: evaluation }
        if evaluation[:pass]
          verdict = :pass
          break
        end
        reflections << evaluation[:feedback]
        store[key] = reflections if store && key
      end
      Result.new(strategy: :reflexion, answer: trials.last[:attempt], verdict: verdict,
                 steps: [], meta: { trials: trials.size, reflections: reflections, history: trials })
    end

    # File-backed failure memory for reflexion. JSON, append-only per key,
    # bounded by the caller's discipline about how many reflections a task
    # key may carry.
    class ReflexionMemory
      def initialize(path)
        @path = path
        @data = File.exist?(path) ? JSON.parse(File.read(path)) : {}
      end

      def [](key) = @data[key.to_s] || []

      def []=(key, value)
        @data[key.to_s] = Array(value).last(20)
        FileUtils.mkdir_p(File.dirname(@path))
        File.write(@path, JSON.pretty_generate(@data))
      end
    end

    # 7. Iterative Self-Refine: draft, critique, revise; the critique's
    # ACCEPT marker is the only exit besides the iteration cap.
    def self_refine(runner, task, max_iters: 3)
      draft = runner.chat(system: SYSTEM, label: "draft",
                          history: [{ role: "user", content: "#{task}\n\nGive your best first answer." }])
      iterations = []
      answer = draft
      (1..max_iters).each do |i|
        critique = runner.chat(
          system: SYSTEM, label: "critique #{i}",
          history: [{ role: "user", content: "Task: #{task}\n\nCurrent answer:\n#{answer}\n\nCritique it concretely. If it is good enough, reply exactly ACCEPT on the first line, otherwise list defects." }]
        )
        iterations << { iteration: i, critique: critique }
        break if critique.to_s.strip[/\A\s*ACCEPT\b/i]

        answer = runner.chat(
          system: SYSTEM, label: "revision #{i}",
          history: [{ role: "user", content: "Task: #{task}\n\nCurrent answer:\n#{answer}\n\nCritique:\n#{critique}\n\nProduce the improved answer." }]
        )
      end
      Result.new(strategy: :self_refine, answer: answer, verdict: :pass,
                 steps: [], meta: { iterations: iterations, accepted: iterations.last&.dig(:critique).to_s.strip.match?(/\A\s*ACCEPT\b/i) })
    end

    # 9. Deterministic reasoning: verified execution. The block is Ruby and
    # its outcome is evidence; no model call is made or permitted.
    def deterministic(_runner, _task, block_call: nil)
      raise ArgumentError, "deterministic requires block_call: a callable returning {ok:, answer:}" unless block_call

      outcome = block_call.call
      Result.new(strategy: :deterministic, answer: outcome[:answer].to_s,
                 verdict: outcome[:ok] ? :pass : :fail, steps: [],
                 meta: { evidence: "ruby execution", detail: outcome[:detail] })
    end

    # 10. Independent Chain of Verification: draft, derive verification
    # questions, answer each with a fresh history, cross-check, revise. The
    # verdict records how many checks agreed.
    def chain_of_verification(runner, task, questions: 3)
      draft = runner.chat(system: SYSTEM, label: "draft",
                          history: [{ role: "user", content: task }])
      qs = runner.chat(
        system: SYSTEM, label: "derive checks",
        history: [{ role: "user", content: "Draft answer:\n#{draft}\n\nGenerate #{questions} independent yes/no verification questions whose answers would expose errors in this draft. Number them." }]
      ).to_s.scan(/^\s*\d+[.)]\s*(.+)$/).flatten.first(questions)
      qs = ["Is the draft complete and correct for the task?"] if qs.empty?
      answers = qs.each_with_index.map do |q, i|
        { question: q,
          answer: runner.chat(system: SYSTEM, label: "verify #{i + 1}",
                              history: [{ role: "user",
                                          content: "Answer independently, yes or no with one line of reason:\n#{q}" }]) }
      end
      agreement = answers.count { |a| a[:answer].to_s.strip[/\Ayes/i] }
      final = runner.chat(
        system: SYSTEM, label: "cross-checked revision",
        history: [{ role: "user", content: "Draft:\n#{draft}\n\nVerification results:\n#{answers.map { |a| "Q: #{a[:question]}\nA: #{a[:answer]}" }.join("\n")}\n\nProduce the corrected final answer." }]
      )
      Result.new(strategy: :chain_of_verification, answer: final,
                 verdict: agreement == answers.size ? :pass : :revised, steps: [],
                 meta: { checks: answers, agreement: agreement, total: answers.size })
    end

    # 11. Counterexamples: propose one concrete refutation, then test it in a
    # fresh history. Model agreement is a judgment, never proof of the claim.
    def counterexamples(runner, task)
      candidate = runner.chat(
        system: SYSTEM, label: "counterexample",
        history: [{ role: "user", content: "Claim:\n#{task}\n\nGive one concrete counterexample that meets the claim's conditions but contradicts its conclusion. Reply exactly NONE if you cannot." }]
      ).to_s.strip
      if candidate.match?(/\ANONE\z/i)
        return Result.new(strategy: :counterexamples, answer: nil, verdict: :inconclusive, steps: [],
                          meta: { candidate: nil, counterexample: false, reason: "no counterexample proposed; absence unproven" })
      end

      verification = verify_counterexample(runner, task, candidate)
      confirmed = verification.to_s.strip.match?(/\AYES\b/i)
      Result.new(strategy: :counterexamples, answer: confirmed ? candidate : nil,
                 verdict: confirmed ? :revised : :inconclusive, steps: [],
                 meta: { candidate: candidate, counterexample: confirmed, verification: verification,
                         evidence: "independent model judgment, not proof" })
    end

    def verify_counterexample(runner, task, candidate)
      runner.chat(
        system: SYSTEM, label: "verify counterexample",
        history: [{ role: "user", content: "Claim:\n#{task}\n\nProposed counterexample:\n#{candidate}\n\nDoes it meet the conditions and contradict the conclusion? Answer YES or NO with one line of reason." }]
      )
    end

    # 12. Circular reasoning: detect cycles in a declared conclusion-to-premise
    # graph. The result covers only that graph; it proves nothing about truth.
    def circular_reasoning(_runner, task, premises:)
      graph = premises.to_h { |claim, dependencies| [claim.to_s, Array(dependencies).map(&:to_s)] }
      missing = graph.values.flatten.uniq - graph.keys
      raise ArgumentError, "undeclared premises: #{missing.sort.join(', ')}" if missing.any?

      cycles = Scan.dependency_cycles(graph)
      Result.new(strategy: :circular_reasoning, answer: cycles.empty? ? task : nil,
                 verdict: cycles.empty? ? :pass : :fail, steps: [],
                 meta: { cycles: cycles, evidence: "deterministic premise graph",
                         scope: "declared premise graph only" })
    end

    # 13. Step-back prompting: abstract the question first, answer grounded
    # second, conditioned on the abstraction.
    def step_back(runner, task)
      abstraction = runner.chat(
        system: SYSTEM, label: "step back",
        history: [{ role: "user", content: "Question: #{task}\n\nState the general principle, concept or constraint this question is an instance of. One paragraph." }]
      )
      answer = runner.chat(
        system: SYSTEM, label: "grounded answer",
        history: [{ role: "user", content: "Question: #{task}\n\nGoverning principle:\n#{abstraction}\n\nAnswer the specific question using that principle." }]
      )
      Result.new(strategy: :step_back, answer: answer, verdict: :pass,
                 steps: [], meta: { abstraction: abstraction })
    end

    # 14. Analogical reasoning: Ruby-side retrieval over a case library
    # (token overlap, stopword-free), then one model call that maps the
    # closest source case onto the target task. Retrieval is deterministic.
    STOPWORDS = %w[the a an and or of to in for on with is are be this that it as
                   at by from what how why when which who].freeze

    def analogical(runner, task, cases:, top_k: 2)
      target = tokenize(task)
      ranked = cases.map { |c| { name: c[:name], text: c[:text], outcome: c[:outcome],
                                 score: (tokenize(c[:text]) & target).size } }
                    .sort_by { |c| -c[:score] }
                    .first(top_k)
      return Result.new(strategy: :analogical, answer: nil, verdict: :fail, steps: [],
                        meta: { reason: "no case library" }) if cases.empty?

      answer = runner.chat(
        system: SYSTEM, label: "analogical transfer",
        history: [{ role: "user", content: "New task: #{task}\n\nClosest solved cases:\n#{ranked.map { |c| "Case #{c[:name]}: #{c[:text]} (outcome: #{c[:outcome]})" }.join("\n\n")}\n\nMap the solved cases onto the new task and give the solution. State the mapping explicitly." }]
      )
      Result.new(strategy: :analogical, answer: answer, verdict: :pass,
                 steps: [], meta: { retrieved: ranked.map { |c| { name: c[:name], score: c[:score] } } })
    end

    # 15. Counterfactual reasoning: flip each assumption, measure the delta,
    # rank assumptions by causal leverage. Deltas are model judgments and the
    # meta records that.
    def counterfactual(runner, task, assumptions:)
      baseline = runner.chat(system: SYSTEM, label: "baseline",
                             history: [{ role: "user", content: "#{task}\n\nAssume: #{assumptions.join('; ')}. Give the expected outcome, one paragraph." }])
      flips = assumptions.each_with_index.map do |a, i|
        delta = runner.chat(
          system: SYSTEM, label: "flip #{i + 1}",
          history: [{ role: "user", content: "Task: #{task}\n\nBaseline outcome:\n#{baseline}\n\nNow assume the opposite of: #{a}. What changes in the outcome, and does the plan still hold? One paragraph." }]
        )
        { assumption: a, delta: delta, material: delta.to_s.match?(/\b(instead|fails|no longer|changes|breaks|invalid)\b/i) }
      end
      Result.new(strategy: :counterfactual, answer: baseline, verdict: :pass,
                 steps: [], meta: { baseline: baseline, flips: flips,
                                    material_assumptions: flips.select { |f| f[:material] }.map { |f| f[:assumption] } })
    end

    # 16. Process supervision: score every intermediate step independently
    # and report the first defective one. The final answer being right is
    # not sufficient; a defective intermediate step fails the run.
    def process_supervision(runner, task, steps:)
      scores = steps.each_with_index.map do |s, i|
        verdict = runner.chat(
          system: SYSTEM, label: "supervise step #{i + 1}",
          history: [{ role: "user", content: "Task: #{task}\n\nReasoning steps so far:\n#{steps.first(i).join("\n")}\n\nStep under review:\n#{s}\n\nIs this step correct and justified? Reply OK or DEFECT with one line." }]
        )
        { step: i + 1, text: s, ok: verdict.to_s.strip[/\AOK\b/i] ? true : false, verdict: verdict }
      end
      first_defect = scores.find { |s| !s[:ok] }
      Result.new(strategy: :process_supervision, answer: steps.last, verdict: first_defect ? :fail : :pass,
                 steps: [], meta: { scores: scores, first_defect: first_defect&.dig(:step) })
    end

    # 17. Adaptive test-time compute: a ladder of tiers, cheapest first.
    # `quality` receives each tier's answer and returns a score 0..1; the
    # run escalates while the score is under `threshold` and tiers remain.
    # Carrier note: production repair already escalates via
    # SpeculativeRepair (small drafts, large verifies); this native ladder
    # generalizes the pattern to arbitrary strategies.
    def adaptive_compute(runner, task, tiers: nil, quality:, threshold: 0.7)
      ladder = tiers || [
        { name: :single, call: ->(r, t) { r.chat(system: SYSTEM, label: "tier single", history: [{ role: "user", content: t }]) } },
        { name: :self_consistency, call: lambda { |r, t|
            res = self_consistency(r, t, n: 3)
            res.answer
          } },
        { name: :best_of_n, call: lambda { |r, t|
            res = best_of_n(r, t, n: 3)
            res.answer
          } }
      ]
      tried = []
      ladder.each do |tier|
        answer = tier[:call].call(runner, task)
        score = quality.call(answer).to_f
        tried << { tier: tier[:name], score: score }
        if score >= threshold
          return Result.new(strategy: :adaptive_compute, answer: answer, verdict: :pass,
                            steps: [], meta: { tier: tier[:name], ladder: tried,
                                               escalated: tried.size > 1 })
        end
      end
      Result.new(strategy: :adaptive_compute, answer: nil, verdict: :fail, steps: [],
                 meta: { tier: nil, ladder: tried, escalated: true,
                         reason: "all tiers under threshold #{threshold}" })
    end

    # 18. Evidence-based model routing: pick the spec with the best measured
    # evidence. `scores` is a hash of spec => number; a `probe` callable may
    # produce the scores at run time. No scores, no route: the method fails
    # loudly instead of guessing. Carrier note: production routing lives in
    # ModelPool (health-skipping round robin) and ModelProbe (measured
    # admission); this native form is the pure decision rule.
    def route(_task, scores: nil, probe: nil)
      measured = scores || probe&.call
      raise ArgumentError, "route requires scores: or probe:" unless measured
      raise ArgumentError, "route received no evidence" if measured.empty?

      best = measured.max_by { |_, v| v.to_f }
      Result.new(strategy: :route, answer: best.first.to_s, verdict: :pass, steps: [],
                 meta: { scores: measured, evidence: "measured scores" })
    end

    # -- shared internals -------------------------------------------------

    def evaluate_reply(runner, task, attempt, trial)
      raw = runner.chat(
        system: SYSTEM, label: "evaluator trial #{trial}",
        history: [{ role: "user", content: "Task: #{task}\n\nAttempt:\n#{attempt}\n\nDoes this attempt fully solve the task? Reply PASS, or FAIL with one concrete lesson for the next attempt." }]
      ).to_s
      if raw.strip[/\APASS\b/i]
        { pass: true, feedback: nil }
      else
        { pass: false, feedback: raw.strip[/\AFAIL\s*(.*)\z/mi] ? Regexp.last_match(1).to_s.strip : raw.strip }
      end
    end

    def extract_final(text)
      text.to_s[/FINAL:\s*(.+?)\s*\z/i, 1] || text.to_s
    end

    def normalize_answer(text)
      text.to_s.strip.downcase.gsub(/\s+/, " ")
    end

    def tokenize(text)
      text.to_s.downcase.scan(/[a-z0-9]+/).reject { |w| STOPWORDS.include?(w) || w.size < 2 }
    end
  end

  # Strict parsing and validation for model JSON. The provider's promise of
  # valid JSON is not evidence; duplicate keys, trailing prose, control tokens
  # and unexpected fields are refused here.
  module StructuredOutput
    Invalid = Class.new(StandardError)
    DuplicateKey = Class.new(Invalid)
    SCHEMA = YAML.safe_load_file(File.expand_path("../../data/execution.yml", __dir__)).fetch("structured_output").freeze
    CONTROL_TOKEN = /\x00|<\|[^>]*\|>|\[INST\]|\[\/INST\]|<<SYS>>/i.freeze

    class StrictHash
      def initialize
        @pairs = {}
      end

      def []=(key, value)
        raise DuplicateKey, "duplicate JSON key #{key.inspect}" if @pairs.key?(key)

        @pairs[key] = value
      end

      def to_h
        @pairs.transform_values do |value|
        case value
        when StrictHash then value.to_h
        when Array then value.map { |item| item.is_a?(StrictHash) ? item.to_h : item }
        else value
        end
      end
      end
    end

    module_function

    def parse(text, contract:, constitution: nil, ledger: nil)
      validate!(parse_json(text), contract, constitution: constitution, ledger: ledger)
    end

    def parse_json(text)
      source = extract_json(text)
      raise Invalid, "control token in model JSON" if source.match?(CONTROL_TOKEN)

      deep_hash(JSON.parse(source, object_class: StrictHash, max_nesting: 32, allow_nan: false))
    rescue JSON::ParserError => error
      # json 3.1 refuses duplicate keys itself, before StrictHash sees them.
      raise DuplicateKey, error.message if error.message.start_with?("duplicate key")

      raise Invalid, "malformed JSON"
    rescue TypeError
      raise Invalid, "malformed JSON"
    end

    def json_schema(contract_name)
      contract = SCHEMA.fetch("contracts").fetch(contract_name.to_s)
      type = contract.fetch("type")
      return proposal_schema if type == "proposal_set"
      return claim_list_schema if type == "claim_list"
      return { "type" => "object", "additionalProperties" => json_schema(contract.fetch("each_contract")) } if type == "map" && contract.key?("each_contract")
      return { "type" => "object", "additionalProperties" => { "type" => "string", "minLength" => 1 } } if type == "map"
      return law_schema if type == "law_citation"
      return evidence_schema if type == "evidence_ref"

      properties = contract.fetch("fields", {}).to_h { |name, field| [name, field_schema(field)] }
      { "type" => "object", "properties" => properties,
        "required" => contract.fetch("required"), "additionalProperties" => false }.compact
    end

    def proposal_schema
      { "type" => "array", "items" => { "type" => "string", "minLength" => 1 }, "minItems" => 3, "maxItems" => 3 }
    end

    def claim_list_schema
      { "type" => "array", "minItems" => 1, "items" => json_schema("claim") }
    end

    def field_schema(field)
      case field.fetch("kind")
      when "enum" then { "type" => "string", "enum" => field.fetch("values") }
      when "nonempty_string" then { "type" => "string", "minLength" => 1 }
      when "proposal_set" then proposal_schema
      when "claim_list" then claim_list_schema
      when "contract_ref" then json_schema(field.fetch("contract"))
      when "string_list" then { "type" => "array", "items" => { "type" => "string", "minLength" => 1 }, "minItems" => field.fetch("min", 1) }
      when "any" then {}
      else raise ArgumentError, "unknown structured-output field kind #{field.fetch('kind')}"
      end
    end

    def law_schema
      { "type" => "object", "properties" => { "id" => { "type" => "string", "minLength" => 1 },
                                           "quote" => { "type" => "string" } },
        "required" => ["id"], "additionalProperties" => false }
    end

    def evidence_schema
      { "type" => "object", "properties" => { "receipt" => { "type" => "string", "minLength" => 1 },
                                           "sha256" => { "type" => "string", "pattern" => "\A[0-9a-f]{64}\z" } },
        "required" => ["receipt"], "additionalProperties" => false }
    end

    def validate!(data, contract_name, constitution: nil, ledger: nil)
      contract = SCHEMA.fetch("contracts").fetch(contract_name.to_s)
      validate_value!(data, contract, "$", constitution: constitution, ledger: ledger)
      data
    end

    # Validation as a question, for optional ballot fields: present-and-invalid
    # is refused like any other malformed field, absent stays absent.
    def valid?(data, contract_name, constitution: nil, ledger: nil)
      validate!(data, contract_name, constitution: constitution, ledger: ledger)
      true
    rescue Invalid
      false
    end

    def with_repair(text, contract:, attempts: 1, constitution: nil, ledger: nil)
      attempts.times do |attempt|
        begin
          return parse(text, contract: contract, constitution: constitution, ledger: ledger)
        rescue Invalid => e
          raise if attempt + 1 >= attempts

          text = yield(e, attempt) || text
        end
      end
      parse(text, contract: contract, constitution: constitution, ledger: ledger)
    end

    def extract_json(text)
      source = text.to_s.strip
      match = /\A\x60{3}(?:json)?[ \t]*\r?\n(.*?)\r?\n\x60{3}\s*\z/mi.match(source)
      return match[1] if match

      source
    end

    def deep_hash(value)
      case value
      when StrictHash then value.to_h
      when Array then value.map { |item| deep_hash(item) }
      else value
      end
    end

    def validate_value!(value, contract, path, constitution:, ledger:)
      case contract.fetch("type")
      when "object" then validate_object!(value, contract, path, constitution: constitution, ledger: ledger)
      when "map" then validate_map!(value, contract, path, constitution: constitution, ledger: ledger)
      when "proposal_set" then validate_proposal_set!(value, path)
      when "claim_list" then validate_claim_list!(value, path)
      when "law_citation" then validate_law_citation!(value, constitution, path)
      when "evidence_ref" then validate_evidence_ref!(value, ledger, path)
      else raise ArgumentError, "unknown structured-output contract type #{contract.fetch('type')}"
      end
    end

    def validate_object!(value, contract, path, constitution:, ledger:)
      raise Invalid, "#{path} must be an object" unless value.is_a?(Hash)

      keys = value.keys.map(&:to_s)
      required = contract.fetch("required")
      optional = contract.fetch("optional", [])
      missing = required - keys
      unknown = keys - required - optional
      unless missing.empty? && unknown.empty?
        raise Invalid, "#{path} fields: missing #{missing.join(', ')}; unknown #{unknown.join(', ')}"
      end

      contract.fetch("fields", {}).each do |name, field|
        next unless value.key?(name) || value.key?(name.to_sym)

        validate_field!(value[name] || value[name.to_sym], field, "#{path}.#{name}", constitution: constitution, ledger: ledger)
      end
      value
    end

    def validate_map!(value, contract, path, constitution:, ledger:)
      raise Invalid, "#{path} must be an object" unless value.is_a?(Hash)
      raise Invalid, "#{path} must not be empty" if value.empty?

      item_contract = if contract.key?("each_contract")
                       SCHEMA.fetch("contracts").fetch(contract.fetch("each_contract"))
                     else
                       { "type" => "object", "required" => [], "optional" => [] }
                     end
      value.each do |key, item|
        raise Invalid, "#{path} key must be a nonempty string" unless key.is_a?(String) && !key.empty?

        if contract.key?("each_field")
          validate_field!(item, { "kind" => contract.fetch("each_field") }, "#{path}.#{key}", constitution: constitution, ledger: ledger)
        else
          validate_value!(item, item_contract, "#{path}.#{key}", constitution: constitution, ledger: ledger)
        end
      end
      value
    end

    def validate_field!(value, field, path, constitution:, ledger:)
      kind = field.fetch("kind")
      case kind
      when "enum"
        raise Invalid, "#{path} must be one of #{field.fetch('values').join(', ')}" unless field.fetch("values").include?(value)
      when "nonempty_string"
        raise Invalid, "#{path} must be a nonempty string" unless value.is_a?(String) && !value.strip.empty?
      when "proposal_set"
        validate_proposal_set!(value, path)
      when "claim_list"
        validate_claim_list!(value, path)
      when "contract_ref"
        validate!(value, field.fetch("contract"), constitution: constitution, ledger: ledger)
      when "any"
        value
      when "string_list"
        raise Invalid, "#{path} must be an array of nonempty strings" unless value.is_a?(Array) &&
          value.size >= field.fetch("min", 1) && value.all? { |item| item.is_a?(String) && !item.strip.empty? }
      else raise ArgumentError, "unknown structured-output field kind #{kind}"
      end
    end

    # Each claim names its epistemic kind: what was observed, what is inferred,
    # what is recommended. The labels stay recorded; they are the seat's own
    # classification, never runtime evidence.
    def validate_claim_list!(value, path)
      valid = value.is_a?(Array) && !value.empty? && value.all? do |claim|
        contract = SCHEMA.fetch("contracts").fetch("claim")
        validate_value!(claim, contract, "#{path}[]", constitution: nil, ledger: nil)
        true
      end
      raise Invalid, "#{path} must be a nonempty array of typed claims" unless valid

      value
    rescue Invalid => e
      raise Invalid, e.message.start_with?(path) ? e.message : "#{path} must be a nonempty array of typed claims"
    end

    def validate_proposal_set!(value, path)
      valid = value.is_a?(Array) && value.size == 3 &&
                value.all? { |idea| idea.is_a?(String) && !idea.strip.empty? } &&
                value.map { |idea| idea.downcase.gsub(/\s+/, " ").strip }.uniq.size == 3
      raise Invalid, "#{path} must be three distinct nonempty proposals" unless valid

      value
    end

    def validate_law_citation!(value, constitution, path)
      raise Invalid, "#{path} must be an object" unless value.is_a?(Hash)
      raise Invalid, "#{path} requires a law id" unless value["id"].is_a?(String) && !value["id"].empty?
      raise Invalid, "#{path} requires a constitution" unless constitution.respond_to?(:law_ids)
      raise Invalid, "#{path} cites unknown law #{value['id']}" unless constitution.law_ids.include?(value["id"])
      raise Invalid, "#{path} quote must be a string" if value.key?("quote") && !value["quote"].is_a?(String)

      value
    end

    def validate_evidence_ref!(value, ledger, path)
      raise Invalid, "#{path} must be an object" unless value.is_a?(Hash)
      raise Invalid, "#{path} requires a receipt id" unless value["receipt"].is_a?(String) && !value["receipt"].empty?
      raise Invalid, "#{path} requires the receipt ledger" unless ledger.respond_to?(:receipts)
      raise Invalid, "#{path} cites unobserved receipt #{value['receipt']}" unless ledger.receipts.any? { |r| r.id == value["receipt"] }
      return value unless value.key?("sha256")

      raise Invalid, "#{path} sha256 must be a digest" unless value["sha256"].is_a?(String) && value["sha256"].match?(/\A[0-9a-f]{64}\z/)

      value
    end
  end
end
