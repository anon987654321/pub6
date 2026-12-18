# frozen_string_literal: true

# Restore ENV after a test overrides values, deleting keys that were unset
# before the override.
module EnvOverrides
  def with_env(overrides)
    backup = overrides.keys.to_h { |key| [ key, ENV[key] ] }
    overrides.each { |key, value| ENV[key] = value }
    yield
  ensure
    backup.each { |key, value| value.nil? ? ENV.delete(key) : ENV[key] = value }
  end
end
