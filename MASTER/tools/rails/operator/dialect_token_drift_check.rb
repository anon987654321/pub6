# frozen_string_literal: true

# CI-facing wrapper around DesignTokens.dialect_token_drift (MASTER/tools/design_tokens.rb)
# -- reports any shared_chrome/luxury value that has drifted from
# MASTER/data/tokens.yml across the per-app copies it is duplicated into.
# Fails CI on drift; fix with `ruby MASTER/tools/design_tokens.rb sync_dialect_tokens`.

require_relative "../../design_tokens"

abort "dialect_token_drift_check: design tokens missing" if DesignTokens.load.empty?
abort "dialect_token_drift_check: no stylesheets found" if DesignTokens.all_scss_files.empty?
findings = DesignTokens.dialect_token_drift
if findings.empty?
  puts "dialect_token_drift_check: ok (shared_chrome/luxury values match MASTER/data/tokens.yml everywhere)"
  exit 0
else
  fix = "ruby MASTER/tools/design_tokens.rb sync_dialect_tokens"
  findings.each { |f| warn "dialect_token_drift_check: #{f} -- run: #{fix}" }
  exit 1
end
