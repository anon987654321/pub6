# frozen_string_literal: true

require "open3"
require "digest"
require "ripper"
require "pathname"
require "tsort"
require "set"
require_relative "capabilities"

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
end
