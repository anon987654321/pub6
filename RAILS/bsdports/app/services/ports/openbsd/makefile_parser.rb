# frozen_string_literal: true

require "pathname"

module Ports
  module Openbsd
    class MakefileParser
      # make(1) operators: = and := assign, += appends, ?= assigns only when the
      # variable is unset. != runs a shell command and is not evaluated here.
      ASSIGNMENT = /\A([A-Z][A-Z0-9_]*(?:-[a-z0-9_]+)?)\s*(\+=|\?=|:=|=)\s*(.*)\z/
      # A value names variables that name others: PKGNAME = ${DISTNAME},
      # DISTNAME = tool-${V}, V = 1.2.
      MAX_EXPANSIONS = 5

      def self.parse(path, pkgpath: nil) = new(path, pkgpath:).parse

      # pkgpath is the port's place in the tree. Left out, it is the two
      # directories above the Makefile, which is wrong for devel/llvm/19.
      def initialize(path, pkgpath: nil)
        @path = Pathname.new(path)
        @pkgpath = pkgpath
      end

      def parse
        return nil unless @path.file?

        vars = extract_variables
        pkgpath = @pkgpath || @path.parent.each_filename.to_a.last(2).join("/")
        category, *rest = pkgpath.split("/")
        # lang/python/3 is the port python; its last directory is a version.
        port_name = rest.reverse.find { |part| !part.match?(/\A\d/) } || rest.last

        {
          name: port_name,
          pkgpath: pkgpath,
          category: category,
          comment: clean_value(expand_vars(main_value(vars, "COMMENT"), vars)),
          maintainer: clean_value(vars["MAINTAINER"]),
          homepage: clean_value(expand_vars(vars["HOMEPAGE"].to_s, vars)),
          version: extract_version(vars, port_name),
          description: read_descr,
          build_depends: parse_depends(vars, "BUILD_DEPENDS"),
          run_depends: parse_depends(vars, "RUN_DEPENDS"),
          test_depends: parse_depends(vars, "TEST_DEPENDS"),
          lib_depends: parse_depends(vars, "LIB_DEPENDS"),
          permit_file_distfiles: permit_distfiles?(vars),
        }
      end

      private

      def extract_variables
        # bsd.port.mk reads ../Makefile.inc for every port, which is where a
        # family such as lang/python keeps what its versions share.
        sources = [ @path, @path.parent.parent.join("Makefile.inc") ].select(&:file?)
        body = sources.map { |source| source.read.scrub }.join("\n").gsub(/\\\r?\n/, " ")
        vars = {}
        body.each_line do |line|
          line = line.strip
          next if line.blank? || line.start_with?("#", ".", "\t")

          match = ASSIGNMENT.match(line)
          next unless match

          key, operator, value = match.captures
          value = value.strip
          case operator
          when "+=" then vars[key] = [ vars[key].presence, value ].compact.join(" ")
          when "?=" then vars[key] = value unless vars.key?(key)
          else vars[key] = value
          end
        end
        vars
      end

      def clean_value(value)
        value.to_s.strip.delete_prefix('"').delete_suffix('"')
      end

      def extract_version(vars, port_name)
        candidates = %w[FULLPKGNAME PKGNAME DISTNAME].flat_map { |key| [ vars["#{key}-main"], vars[key] ] }
        candidates << "#{vars["GH_PROJECT"]}-#{vars["GH_TAGNAME"].delete_prefix("v")}" if vars["GH_TAGNAME"]
        candidates.compact.each do |raw|
          expanded = expand_vars(raw, vars)
          # A make modifier such as ${DISTNAME:L} is not evaluated here, and
          # printing it would pass its source off as a version.
          next if expanded.include?("$")

          stripped = expanded.sub(/\A#{Regexp.escape(port_name)}-/, "")
          return stripped if stripped.present? && stripped != expanded
          # The distfile may carry another name: py-yaml ships as pyyaml-6.0.
          version = expanded[/-v?(\d\S*)\z/, 1]
          return version if version
          return expanded if expanded.match?(/\d/)
        end
        nil
      end

      # A port of several packages writes COMMENT-main and LIB_DEPENDS-main.
      def main_value(vars, key) = vars["#{key}-main"] || vars[key].to_s

      def expand_vars(value, vars)
        MAX_EXPANSIONS.times do
          expanded = value.gsub(/\$\{([A-Z0-9_]+(?:-[a-z0-9_]+)?)\}/) { vars[Regexp.last_match(1)].to_s }
          return expanded if expanded == value

          value = expanded
        end
        value
      end

      # bsd.port.mk(5) writes a dependency as [STEM-spec:]pkgpath[,flavor][:target],
      # so the package path is the part with a slash in it and the rest is dropped.
      def parse_depends(vars, key)
        value = [ vars[key], vars["#{key}-main"] ].compact.join(" ")
        expand_vars(value, vars).split.filter_map do |token|
          path = token.split(":").find { |part| part.include?("/") }
          path = path.to_s.split(",").first.to_s.sub(/[><=].*/, "")
          path if path.include?("/") && !path.match?(/[$(]/)
        end.uniq
      end

      # pkg/DESCR, or pkg/DESCR-main for a port of several packages.
      def read_descr
        files = %w[pkg/DESCR pkg/DESCR-main DESCR].map { |name| @path.parent.join(name) }
        files.find(&:file?)&.read&.scrub&.strip
      end

      # bsd.port.mk(5): PERMIT_DISTFILES is "Yes" or the reason it may not be
      # mirrored, and defaults to "Yes" when PERMIT_PACKAGE is "Yes".
      def permit_distfiles?(vars)
        value = vars.key?("PERMIT_DISTFILES") ? vars["PERMIT_DISTFILES"] : vars["PERMIT_PACKAGE"]
        value.to_s.strip.casecmp?("yes")
      end
    end
  end
end
