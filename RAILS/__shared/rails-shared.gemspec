# frozen_string_literal: true

Gem::Specification.new do |spec|
  spec.name = "rails-shared"
  spec.version = "0.1.0"
  spec.authors = ["pub6"]
  spec.summary = "Shared engine for Rails applications"
  spec.files = Dir[
    "{app,config,db,frontend,lib,public,vendor}/**/*",
    "README.md",
    "test/**/*",
  ].select { |f| File.file?(f) }
  spec.metadata = { "sass_load_path" => "app/assets/stylesheets" }
  spec.require_paths = ["lib"]
  spec.add_dependency "rails", ">= 8.0"
  # brgen's merchant feed and bsdports's RSS view; arrived only transitively through actionview.
  spec.add_dependency "builder", ">= 3.2"
  # AccountExporter's writer. Ruby 3.4 unbundled csv, so requiring it needs a declared dependency.
  spec.add_dependency "csv", ">= 3.3"
  spec.add_dependency "pundit", ">= 2.3"
  spec.add_dependency "rotp", ">= 6.3"
  spec.add_dependency "rqrcode", ">= 2.2"
  spec.add_dependency "chunky_png", ">= 1.4"
  spec.add_dependency "omniauth", ">= 2.1"
  spec.add_dependency "omniauth-oauth2", ">= 1.9", "< 2"
  # jwt stays < 3: webpush 1.1.0 (latest) pins jwt ~> 2.0, so >= 3.3.1 is
  # unsatisfiable here; GHSA-gp6v-qjfx-hrxc is argued in bundler-audit.yml.
  spec.add_dependency "jwt", ">= 2.10", "< 3"
  spec.add_dependency "omniauth-google-oauth2", ">= 1.1"
  spec.add_dependency "omniauth-github", ">= 2.0"
  spec.add_dependency "omniauth-rails_csrf_protection", ">= 1.0"
  spec.add_dependency "webpush", ">= 1.1"
  spec.add_dependency "ruby_llm", ">= 2.1.1", "< 3"
end
