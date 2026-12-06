# frozen_string_literal: true

# What brgen's suite is, said once. bin/rails test globs test/**/*_test.rb from
# the app root, which reaches none of the mountable verticals beside it, so
# ci.rb and brgen/config/application.rb both widen Rails' DEFAULT_TEST to these
# roots. Paths are relative to the app root.
module Pub5TestScope
  ROOTS = "{test,engines/*/test,engines/*/*/test,engines/*/engines/*/test,../__shared/test}"
  GLOB = "#{ROOTS}/**/*_test.rb".freeze
  EXCLUDE = "#{ROOTS}/{system,dummy,fixtures}/**/*_test.rb".freeze
end
