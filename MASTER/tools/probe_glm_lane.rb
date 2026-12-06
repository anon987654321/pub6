# frozen_string_literal: true

# Proves the GLM lane end to end through the real dispatcher before any /fix
# boot (GLM.md, "Model routing"). Start the gateway first, then:
#
#   MASTER_MODEL=gateway:glm-5.3-flash MASTER_GATEWAY_URL=http://127.0.0.1:8080/v1 \
#     ruby tools/probe_glm_lane.rb
#
# Prints "OK: GLM-LANE-OK" and exits 0 on success; aborts non-zero otherwise.
# Exercises, in order: a plain text turn, a tool-call turn, and the
# tool-result round trip the repair loop depends on.

require File.expand_path("../lib/master", __dir__)

provider = Master::Provider.from_env
abort "lane probe: no provider configured; set MASTER_MODEL=provider:model" unless provider
puts "provider: #{provider.label}"

# 1. Plain text turn.
reply = provider.chat(system: "You are a lane probe. Answer exactly as instructed.",
                      history: [{ role: :user, text: "Reply with exactly: OK: GLM-LANE-OK" }],
                      tools: [])
puts "probe1 text: #{reply[:text].inspect}"
abort "lane probe FAILED: unexpected text" unless reply[:text].include?("GLM-LANE-OK")

# 2. Tool call turn through Master::Tools::SPECS.
specs = Master::Tools::SPECS
reply2 = provider.chat(system: "You are a lane probe. Use tools when asked.",
                       history: [{ role: :user,
                                   text: "Use the read tool on path README.md. Make the tool call; do not invent content." }],
                       tools: specs)
abort "lane probe FAILED: no tool_calls returned" if reply2[:calls].empty?
call = reply2[:calls].first
puts "probe2 call: #{call[:name]} #{call[:args].inspect}"
abort "lane probe FAILED: wrong tool #{call[:name]}" unless call[:name] == "read"

# 3. Tool-result round trip (role :tool back into history).
history = [
  { role: :user, text: "Use the read tool on path README.md. Make the tool call; do not invent content." },
  { role: :assistant, text: reply2[:text], calls: reply2[:calls] },
  { role: :tool, id: call[:id], name: "read", result: "# pub6\n\nprobe content line\n" }
]
reply3 = provider.chat(system: "You are a lane probe.", history: history, tools: specs)
puts "probe3 text: #{reply3[:text].inspect}"
abort "lane probe FAILED: no text after tool result" if reply3[:text].strip.empty?

puts "OK: GLM-LANE-OK"
