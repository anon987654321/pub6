# frozen_string_literal: true

# Bullet and Rack::MiniProfiler load only for local work (development and test).
# Both gems are declared `require: false`, so Bundler.require never loads them:
# this file is what switches them on, and production never loads either gem.
#
# Neither a missing gem nor a bullet that raises RuntimeError at require time,
# because the pinned Rails edge is newer than the versions it knows, may abort
# boot. Bullet leaves a half-defined module behind when it raises, so only a
# clean require counts as loaded.

bullet_loaded = false

if Rails.env.local?
  begin
    require "bullet"
    bullet_loaded = true
  rescue LoadError
    nil
  rescue RuntimeError => e
    warn "bullet disabled: #{e.message}"
  end

  begin
    require "rack-mini-profiler"
  rescue LoadError
    nil
  end
end

if bullet_loaded
  Bullet.enable = true
  Bullet.bullet_logger = true
  Bullet.rails_logger = true
  Bullet.add_footer = false
  # Raising in test makes an N+1 a failing check rather than a log nobody reads.
  Bullet.raise = true if Rails.env.test?
end

if defined?(Rack::MiniProfiler) && Rails.env.development?
  Rack::MiniProfiler.config.auto_inject = true
end
