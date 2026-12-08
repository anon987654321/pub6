# frozen_string_literal: true

# Run amber's daily declutter hygiene and say what happened, on stdout.
#
# DeclutterHygieneJob has no enqueuer while amber holds no resident Solid
# Queue worker: drain-jobs.sh only starts a worker for a queue that already
# has due rows, so a job whose only trigger is its own recurring schedule --
# nothing else ever enqueues it -- can never get the worker it needs to be
# enqueued in the first place.
#
# Fed to `bin/rails runner` by declutter-hygiene.sh, which is what cron calls.
#
# The load guard ships in the app's own __shared/lib (RAILS owns it since
# 4480c9d). An older release without it reports the load as unknown rather
# than failing after the work is done.
guard = Rails.root.join("..", "__shared", "lib", "operator", "load_average.rb")
require guard.to_s if guard.exist?
load_now = -> { defined?(Operator::LoadAverage) ? Operator::LoadAverage.one.inspect : "unknown" }

started = Time.now
overdue_before = DeclutterChallenge.overdue.count

DeclutterHygieneJob.new.perform

overdue_after = DeclutterChallenge.overdue.count
nudges = Recommendation.declutter.where(created_at: started..).count

puts format(
  "expired_challenges=%d box_nudges=%d in %.1fs load=%s",
  overdue_before - overdue_after, nudges, Time.now - started, load_now.call
)
