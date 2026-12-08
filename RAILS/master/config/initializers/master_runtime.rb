# frozen_string_literal: true

require Rails.root.join("../../MASTER/lib/master").to_s
require Rails.root.join("../../MASTER/lib/master/web").to_s

# One runtime per Falcon worker. Do not open operator state during Rails
# inspection tasks, and do not expose a half-configured public service.
lock = Mutex.new
runtime = nil
Rails.application.config.x.master_runtime = -> do
  lock.synchronize { runtime ||= Master::Web.public_from_env }
end
