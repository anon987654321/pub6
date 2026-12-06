# frozen_string_literal: true

# RUN_JOBS_INLINE moves jobs from inline execution (ApplicationJob.run_inline!)
# to Solid Queue without editing job classes. Set RUN_JOBS_INLINE=false in the
# process environment (rc.d, systemd, deploy.yml) on machines that run the Solid
# Queue supervisor. The default, true, keeps current deployments inlining
# critical mail jobs.
#
# This initializer holds the documentation only; ApplicationJob.run_inline!
# reads the flag.
