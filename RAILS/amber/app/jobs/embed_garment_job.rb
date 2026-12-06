# frozen_string_literal: true

# Nothing in this tree enqueues this class any more. It stays until the queue
# holding its rows has drained: a row naming a deleted class raises NameError
# when a worker finally picks it up, and amber's queue has never drained - no
# Solid Queue supervisor has run on vm23 (rc.d/<app>_jobs: 103 enqueued,
# 0 finished, 2026-08-12).
#
# Removal precondition, on the box, after the worker has run:
#
#   sqlite3 -readonly /home/amber/app/storage/production_queue.sqlite3 \
#     "select count(*) from solid_queue_jobs where class_name = 'EmbedGarmentJob';"
#
# Zero rows, and this file goes. Until then it is the back-compat alias for
# callers and queued rows; the implementation is FingerprintGarmentJob's local
# fingerprint.
class EmbedGarmentJob < FingerprintGarmentJob
end
