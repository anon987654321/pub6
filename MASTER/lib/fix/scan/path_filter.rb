# frozen_string_literal: true

module Master
  module Fix
    module Scan
      # What the scanner refuses to look at. Every entry here is a path nobody
      # authored, so a finding against it is a finding against a generator and
      # a fix to it is reverted by the next build. `bin/check --ladder`'s full mode runs
      # /fix over whatever the scan walked, so this list is also what stops an
      # autofix pass rewriting vendored and rendered output.
      module PathFilter
        module_function

        # `.cache` and `scratch` (2026-08-11): `cache` was listed and `.cache`
        # was not, which bin/check --ladder already warned about in a comment rather than
        # fixing. `scratch` is the same shape — STUDIO/dilla/.cache holds a
        # demucs virtualenv, so `/scan ../STUDIO/dilla` walked 24,521 files,
        # about 5,000 of them pip's vendored copy of packaging, to reach the 36
        # Ruby files the tool is made of. Skipping both: 793 files in 38s, and
        # the findings are about dilla instead of about torch. Nothing under
        # either segment is git-tracked anywhere in this repo, so nothing under
        # either can be authored or refactored — and /fix descends the same
        # tree, so an autofix pass could rewrite a vendored Python package that
        # the next `pip install` silently reverts.
        #
        # reports/ is generated output. Scanning it meant the top
        # COPY_PASTE_BLOCK findings were JSON manifests from three
        # screenshot-calibration runs, which share keys because they share a
        # schema — and the advice attached to them was "extract a module or
        # template". Nothing in there is authored, so nothing can be refactored.
        #
        # Comments stay above the %w literal: inside it, every word of one is an
        # entry, and a directory named "schema" or "module" would vanish.
        #
        # .claude/ (2026-10-03): the worktrees under it are full second trees of
        # the same repo, git-tracked content included, and no scan root names
        # them — today. One scan widened to the repo root walks 160 MB of
        # duplicate findings that nothing can attribute, so the whole segment is
        # off the walk for the same reason `reports` is.
        SKIP_PATH_SEGMENTS = %w[
          .git vendor node_modules tmp log coverage .bundle storage cache dist build
          knowledge fixtures .cache scratch
          site-packages venv .venv venv-demucs __pycache__
        ].freeze

        # Generated report output, but only outside an app's views: `app/views/**/reports/` is authored code that
        # the plain segment rule swallowed.
        GENERATED_REPORTS = "reports"

        # The agent worktrees under .claude are full second trees; .claude/settings.json is authored and linted.
        AGENT_WORKTREES = %w[.claude/worktrees].freeze

        # Spelled relative to MASTER, and matched relative to whatever root the
        # scan was given — which are the same thing only when MASTER scans
        # itself. `bin/check --ladder` and every cross-tree run pass the repo root, where
        # these paths arrive as `MASTER/web/public/face.runtime.js` and matched
        # nothing: the generated face runtime, the two bundles and the three
        # build were scanned, reported, and offered to /fix. face.runtime.js
        # opens with "do not edit by hand" and is rewritten by
        # assets:build_face_runtime, so a fix there survives until the next
        # build and then vanishes — the same loop the db/schema.rb note below
        # describes. Matching the MASTER-prefixed form too makes the list mean
        # the same thing from both roots.
        # The four generated face bundles are their own constant because
        # lib/operator/self_findings.rb needs the same four and had its own copy of
        # them inside a regex. One fact, one home; the census reads this.
        GENERATED_FACE_BUNDLES = %w[
          MASTER/web/public/three.face.module.js MASTER/web/public/face.runtime.js
          MASTER/web/public/face.modules.bundle.js MASTER/web/public/face_vision.bundle.js
        ].freeze

        # The self-findings ratchet ceiling is written atomically by
        # Operator::SelfFindings.record, and its member blocks are one line per
        # finding: the recorded baseline holds 31,585 law members, so the file
        # passes STRUCTURED_DATA_MAX_LINES in file_processor and every whole-tree
        # observe of MASTER either crashed the scan report or carried the file as
        # a failed read. The census's readers (ratchets, the drift test) parse
        # the YAML directly and never through the scanner, so a finding here
        # would be a finding against the writer — the same loop that made
        # db/schema.rb a suffix skip. Both spellings, for the same dual-root
        # reason the face bundles carry theirs.
        SELF_FINDINGS_CEILING = %w[data/self_findings.yml MASTER/data/self_findings.yml].freeze
        # The constitutional trace is append-only runtime evidence, not source.
        # A whole-tree graph once treated its long JSONL rows as JavaScript-like
        # text and timed out in path-reference regexes before /fix could begin.
        # Rotation keeps one generation (`.jsonl.1`); a 5 MB rotated copy is what
        # still timed out the graph on 2026-11-29 after only the live file was skipped.
        CONSTITUTIONAL_TRACE = %w[
          .constitutional_violations.jsonl MASTER/.constitutional_violations.jsonl
          .constitutional_violations.jsonl.1 MASTER/.constitutional_violations.jsonl.1
        ].freeze
        # MASTER_LOCAL_PATHS: runtime state and toolchain build artifacts that
        # live inside MASTER. `.master` holds the loop's own journals; `runtime`
        # holds redirected live state. `.tools` is what bin/dev-bootstrap builds
        # into — the vendored Ruby prefix and, between runs, the hundreds of
        # megabytes of unpacked build sources beside it. None of it is authored
        # here, and a whole-tree walk that ingests it turned the 2026-11-26 /fix
        # RAILS review pass into a 4 GB OOM kill: 4406 corpus candidates for
        # 3709 authored files, the reference graph analyzing ruby's own spec
        # suite ("invalid byte sequence in UTF-8" at
        # .tools/ruby-3.4.7/spec/... was the first symptom).
        MASTER_LOCAL_PATHS = %w[.master runtime .tools].flat_map { |path| [path, "MASTER/#{path}"] }.freeze
        SKIP_RELATIVE_PATHS = (MASTER_LOCAL_PATHS + AGENT_WORKTREES + GENERATED_FACE_BUNDLES +
                               SELF_FINDINGS_CEILING + CONSTITUTIONAL_TRACE + %w[
          MASTER/web/public/assets MASTER/web/script/three_build
          MASTER/web/node_modules MASTER/web/tmp MASTER/web/log
        ]).freeze

        # Not authored anywhere: `builds/` is what dartsass compiles the tracked
        # _*.scss into, so every finding in it is a duplicate of one already
        # reported against the source, and fixing the copy is undone by the next
        # `bin/rails css:build`.
        #
        # Each entry names a path that is tracked or gitignored build output;
        # test_scan_path_filter holds that, because an exemption whose subject is
        # gone excuses whatever next takes its name.
        #
        # public/assets/ is what Propshaft precompiles into, gitignored in every
        # app, and a finding there is a finding against a digest copy.
        SKIP_PATH_FRAGMENTS = %w[
          public/assets/
          app/assets/builds/
        ].freeze

        # Third-party assets checked in under public/ rather than vendor/, so the
        # `vendor` segment never matched them. lightgallery arrived minified from
        # jsDelivr and swiper is a `.min.css` bundle; both were reported for
        # touch-target size and missing prefers-reduced-motion, neither of which
        # anyone here can fix without forking the library. `.min.*` is the general
        # form of the same claim: minified means generated elsewhere.
        VENDORED_ASSET = %r{
          /public/(?:lightgallery|swiper[\w.-]*|photoswipe[\w.-]*)\.(?:css|js)\z
          | \.min\.(?:css|js)\z
        }x
        # Rails writes these; ActiveRecord::SchemaDumper does not emit a
        # frozen_string_literal magic comment, so FROZEN_STRING_LITERAL
        # (autofix: true) added one and the next `db:migrate` stripped it again.
        # That loop produced a spurious dirty db/schema.rb for whoever migrated
        # next, on a shared git index where a stray modification gets swept into
        # someone else's commit. Matched by suffix rather than prefix because
        # they sit under RAILS/<app>/, and the scan root is the repo.
        #
        # app/views/pwa/service-worker.js is Workbox's minified bundle, written per
        # app by `npm run build:pwa` (MASTER/tools/rails/build_workbox.mjs): every finding
        # in it is about Workbox, and the next build undoes any fix.
        SKIP_PATH_SUFFIXES = %w[db/schema.rb db/structure.sql app/views/pwa/service-worker.js].freeze

        def skip_path?(path, root: nil)
          segments = relative_segments(path, root)
          return true if SKIP_PATH_SEGMENTS.any? { |segment| segments.include?(segment) }
          return true if segments.include?(GENERATED_REPORTS) && !segments.include?("app")

          rel = relative_path(path, root)
          return true if SKIP_PATH_SUFFIXES.any? { |suffix| rel == suffix || rel.end_with?("/#{suffix}") }
          return true if SKIP_PATH_FRAGMENTS.any? { |fragment| rel.include?(fragment) }
          return true if VENDORED_ASSET.match?(rel)

          SKIP_RELATIVE_PATHS.any? do |prefix|
            under?(rel, prefix) || under?(master_relative(path), prefix) || under?(repo_relative(path), prefix)
          end
        end

        def under?(rel, prefix) = rel == prefix || rel.start_with?("#{prefix}/")

        # A scan rooted inside the face — `/scan face` is MASTER/web/public —
        # sees face.runtime.js as a bare basename that no repo-relative entry
        # matches, so the generated bundles and public/assets were walked and
        # offered to /fix. Anchoring on MASTER and on the repo as well makes the
        # list hold from any root beneath it.
        def master_relative(path)
          relative_path(path, Master::ROOT)
        end

        def repo_relative(path)
          relative_path(path, Master::REPO_ROOT)
        end

        def relative_segments(path, root)
          relative_path(path, root).split(File::SEPARATOR)
        end

        def relative_path(path, root)
          return path.to_s unless root

          expanded = File.expand_path(path)
          base = File.expand_path(root)
          return path.to_s unless expanded == base || expanded.start_with?("#{base}#{File::SEPARATOR}")

          expanded.delete_prefix(base).delete_prefix(File::SEPARATOR)
        end
      end
    end
  end
end
