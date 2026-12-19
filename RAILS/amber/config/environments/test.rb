# frozen_string_literal: true

require File.expand_path("../../../__shared/config/environments/test.rb", __dir__)

# The job adapter stays in test mode. The status label reads worker heartbeats
# directly, so Solid Queue's models need the same database role as production.
Rails.application.configure do
  config.solid_queue.connects_to = { database: { writing: :queue } }
end
