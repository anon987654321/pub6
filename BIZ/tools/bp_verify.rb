# frozen_string_literal: true

require "tmpdir"

# The same production chain, without printing, publishing or touching a
# previously generated plan. Perceptual and legal review remain separate.
Dir.mktmpdir("master-biz-verify-") do |output|
  env = { "BIZ_OUT_DIR" => output, "BIZ_TREE" => File.expand_path("..", __dir__) }
  %w[bp_build.mjs bp_retemplate.mjs bp_check.mjs].each do |step|
    puts "biz0: #{step}"
    system(env, "node", File.join(__dir__, step), exception: true)
  end
end
