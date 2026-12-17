# frozen_string_literal: true

# Reads the value that follows a flag. Shared by the entrypoint and by the lib
# files that the entrypoint loads, so each can be required on its own.
def argv_flag(flag)
  idx = ARGV.index(flag)
  idx && ARGV[idx + 1]
end
