#!/usr/bin/env ruby
# frozen_string_literal: true

# Verifies low-level OPERATOR identity hygiene without requiring app dependencies.
# Run from the repository root:
#   ruby OPENBSD/checks/verify_deploy_identity.rb [path/to/_deploy.sh]

require "open3"
require "yaml"
require_relative "../lib/utf8"
require_relative "../lib/master_release"

# The functions every app's deploy script reaches through _deploy.sh.
SHARED_FUNCTIONS = %w[deploy_tracked_app need_cmd run_rails_as_app install_rcd relayd_add_relay].freeze

# Which of `names` the shell does not define after sourcing `library`.
#
# Asked of zsh rather than of the text: "deploy_tracked_app()" in a comment, or
# in a function defined in a file _deploy.sh no longer sources, satisfied a
# string search while every app deploy would have died on "command not found".
# Sourcing is safe because the library files only define functions.
def template_placeholders(content)
  content.to_s.scan(/%[A-Z][A-Z0-9_]*%/).uniq
end

def shell_functions_missing(library, names)
  out, = Open3.capture2e("zsh", "-c", 'source "$1" && shift && whence -w "$@"', "zsh", library, *names)
  defined = out.scan(/^(\w+): function$/).flatten
  names - defined
rescue Errno::ENOENT
  names
end

# Source inventory is not a live release attestation.
def native_master_source_failures(root)
  Deploy::MasterRelease::REQUIRED.filter_map do |path|
    full = File.join(root, path)
    "missing or symlinked native MASTER source: #{path}" unless File.file?(full) && File.realpath(full) == full
  end
end

return unless $PROGRAM_NAME == __FILE__

abort "deploy_identity: prohibited on production" if Master::ProductionHost.detected?

ROOT = File.expand_path("../..", __dir__)
RAILS_ROOT = File.join(ROOT, "RAILS")
APPS_FILE = File.join(RAILS_ROOT, "apps.yml")
SHARED_DEPLOY = File.join(RAILS_ROOT, "_deploy.sh")
SHARED_BUNDLE = File.join(RAILS_ROOT, "_bundle.sh")

# The production bundle runs as the app user, so its flags live in the root-owned task helper.
RAILS_TASK = File.join(ROOT, "OPENBSD", "mirror", "usr", "local", "libexec", "rails-task.ksh")
# An argument names another library to source, so a test can hand the function
# check one that defines nothing and watch the run fail.
FUNCTION_LIBRARY = ARGV.fetch(0, SHARED_DEPLOY)
# Deploy identity is about what vm23 serves: a deployed: false app has no
# domain, port lane or deploy script yet (see Deploy::Inventory#load_apps).
metadata = YAML.load_file(APPS_FILE).fetch("apps").reject { |_app, meta| meta["deployed"] == false }

failures = []
ports = Hash.new { |h, k| h[k] = [] }
domains = Hash.new { |h, k| h[k] = [] }
shared_functions = File.file?(SHARED_DEPLOY) ? File.read(SHARED_DEPLOY) : ""
shared_functions += File.file?(SHARED_BUNDLE) ? File.read(SHARED_BUNDLE) : ""
shared_functions += File.file?(RAILS_TASK) ? File.read(RAILS_TASK) : ""

failures << "missing shared deploy functions: #{SHARED_DEPLOY}" if shared_functions.empty?
missing_functions = File.file?(FUNCTION_LIBRARY) ? shell_functions_missing(FUNCTION_LIBRARY, SHARED_FUNCTIONS) : SHARED_FUNCTIONS
failures << "sourcing #{FUNCTION_LIBRARY} defines no #{missing_functions.join(', ')}" if missing_functions.any?
# Frozen bundle verification is read-only. Production installation is refused.
task_source = File.file?(RAILS_TASK) ? File.read(RAILS_TASK) : ""
failures << "shared bundler helper missing frozen check" unless task_source.include?("BUNDLE_FROZEN=true $bundle check")
failures << "production bundle-install is not explicitly refused" unless
  task_source.match?(/bundle-install\)\s+echo "rails-task: refused dependency installation[^\n]*\n\s+exit 69/)

failures << "shared bundler helper missing without config" unless shared_functions.include?(
  "export BUNDLE_WITHOUT=development:test",
)
# vm23 verifies the workstation-built bundle; it never installs one itself.
deploy_source = File.file?(SHARED_DEPLOY) ? File.read(SHARED_DEPLOY) : ""
failures << "shared deploy helper installs gems on the host" if deploy_source.include?("bundle_install_as_app")

shared_checks = {
  'need_cmd "$RUBY" "$BUNDLE" doas' => "shared deploy helper must require the resolved ruby, bundle and doas",
  'run_rails_as_app "$app_name" "$APP_DIR" "bundle-check"' => "shared deploy helper missing the read-only bundle check",
  'install_rcd "$APP_NAME" "$APP_DIR" "$APP_PORT" "$APP_NAME"' => "shared deploy helper missing standard rc.d install call",
  'relayd_add_relay "$APP_NAME" "$APP_DOMAIN" "$APP_PORT"' => "shared deploy helper missing standard relay call"
}

shared_checks.each do |needle, message|
  failures << message unless shared_functions.include?(needle)
end

metadata.each do |app, expected|
  script = File.join(ROOT, expected.fetch("deploy_script"))
  deploy_root = expected["deploy_root"] || expected["app_path"]
  app_path = File.join(ROOT, deploy_root)
  readme = File.join(RAILS_ROOT, app, "README.md")
  gemfile = File.join(app_path, "Gemfile")
  routes = File.join(app_path, "config", "routes.rb")

  ports[expected.fetch("port")] << app
  domains[expected.fetch("domain")] << app

  failures << "missing app directory for #{app}: #{app_path}" unless Dir.exist?(app_path)
  failures << "missing README for #{app}: #{readme}" unless app == "master" || File.file?(readme)

  unless File.file?(script)
    failures << "missing deploy script for #{app}: #{script}"
    next
  end

  if deploy_root == "MASTER/web"
    failures.concat(native_master_source_failures(ROOT))
    puts "deploy_identity: native MASTER source only; live migration and rollback unverified"
    next
  end

  failures << "missing Gemfile for #{app}: #{gemfile}" unless File.file?(gemfile)
  failures << "missing routes for #{app}: #{routes}" unless File.file?(routes)

  content = File.read(script)

  checks = {
    "set -euo pipefail" => "missing strict mode for #{app}",
    "APP_NAME=#{app}" => "wrong APP_NAME for #{app}",
    "APP_DOMAIN=#{expected.fetch("domain")}" => "wrong APP_DOMAIN for #{app}",
    "APP_PORT=#{expected.fetch("port")}" => "wrong APP_PORT for #{app}",
    "SCRIPT_DIR=${0:a:h}" => "missing zsh script dir resolution for #{app}",
    "SRC_DIR=${SCRIPT_DIR}" => "missing source dir for #{app}",
    "SHARED_BUNDLE_CACHE" => "missing shared bundle cache for #{app}",
    '. "${SCRIPT_DIR:h}/_deploy.sh"' => "missing shared deploy source for #{app}",
    'deploy_tracked_app "$APP_NAME"' => "missing shared deploy entrypoint for #{app}"
  }

  checks.each do |needle, message|
    failures << message unless content.include?(needle)
  end

  failures << "template placeholder left in #{app}" unless template_placeholders(content).empty?
  failures << "deprecated bundler flags left in #{app}" if content.include?("bundle install --deployment --without")
  failures << "hard-coded amber bundle coupling left in #{app}" if content.include?("/home/amber/.bundle/gems") && app != "amber"
  failures << "unquoted cp source in #{app}" if content.include?("cp -R ${SRC_DIR}")

  if File.file?(readme)
    readme_content = File.read(readme)
    failures << "README missing deploy script path for #{app}" unless readme_content.include?(expected.fetch("deploy_script")) || readme_content.include?("#{app}.sh")
  end

  if File.file?(gemfile) && File.file?(readme)
    gemfile_content = File.read(gemfile)
    readme_content = File.read(readme)
    if gemfile_content.include?('gem "sqlite3"') &&
       readme_content.match?(/Rails 8, PostgreSQL/) &&
       !gemfile_content.include?('gem "pg"')
      failures << "Database provider drift mismatch verified inside production definitions for #{app}"
    end
  end

  if File.file?(routes)
    routes_content = File.read(routes)
    failures << "missing health route for #{app}" unless routes_content.include?("rails/health#show")
  end
end

ports.each do |port, apps|
  failures << "port collision #{port}: #{apps.join(', ')}" if apps.size > 1
end

domains.each do |domain, apps|
  failures << "domain collision #{domain}: #{apps.join(', ')}" if apps.size > 1
end

if failures.empty?
  puts "OPERATOR source identity verification passed for #{metadata.keys.join(', ')}; no live deployment verified"
else
  warn "OPERATOR identity verification failed:"
  failures.each { |failure| warn "- #{failure}" }
  exit 1
end
