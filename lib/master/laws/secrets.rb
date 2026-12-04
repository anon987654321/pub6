# frozen_string_literal: true

module Master
  Law.define("secret_in_source", principle: "SECRETS_STAY_OUT", files: ["*"]) do |text|
    pattern = Regexp.union(
      /-----BEGIN (RSA |EC |DSA |OPENSSH )?PRIVATE KEY-----/,
      /\bAKIA[0-9A-Z]{16}\b/,
      /\b(sk-ant-[\w-]{20,}|sk-(proj-)?[A-Za-z0-9]{32,}|ghp_[A-Za-z0-9]{36}|github_pat_\w{40,}|xox[abp]-[\w-]{10,})/,
      /\b(password|passwd|secret|api_key|apikey|token)\b\s*[:=]\s*["'][^"'\s$\#{}]{8,}["']/i
    )
    Law.matching(text, pattern, "credential in source; read it from the environment or a secret store")
  end
end
