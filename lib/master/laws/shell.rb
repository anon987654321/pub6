# frozen_string_literal: true

module Master
  Law.define("shell_strict_mode", principle: "STRICT_SHELL", files: ["*.{sh,zsh}"],
                                  shebang: /\b(ba|z|k)?sh\b/) do |text|
    head = text.lines.first(15).join
    strict = /set\s+-[a-z]*e|set\s+-o\s+errexit|setopt\s+(err_exit|errexit)/
    [[1, "script does not fail fast (set -eu or setopt err_exit)"]] unless strict.match?(head)
  end

  Law.define("shell_batch_delete", principle: "NEVER_BATCH_DELETE",
                                   files: ["*.{sh,zsh,rb,yml}", "Rakefile", "Makefile"],
                                   shebang: /\b(ba|z|k)?sh\b/) do |text|
    Law.matching(text, /\brm\s+-[a-zA-Z]*(rf|fr|Rf|fR)\b[^\n]*[*$]/,
                 "recursive forced delete of a glob or variable")
  end
end
