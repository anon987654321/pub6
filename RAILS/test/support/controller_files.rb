# frozen_string_literal: true

# The controller corpus both rate-limit contracts read: every app, every
# vertical engine and the shared concerns.
module ControllerFiles
  RAILS_ROOT = File.expand_path("../..", __dir__)

  def controllers
    @controllers ||= Dir[
      File.join(RAILS_ROOT, "{brgen,amber,bsdports}/app/controllers/**/*.rb"),
      File.join(RAILS_ROOT, "#{EngineRoots::GLOB}/app/controllers/**/*.rb"),
      File.join(RAILS_ROOT, "__shared/app/controllers/**/*.rb"),
    ].sort
  end
end
