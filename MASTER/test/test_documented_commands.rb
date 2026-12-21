# frozen_string_literal: true

require_relative "helper"

# 1373: verify every documented command. Dispatching each offline command
# with no arguments must answer a well-formed verdict — a handler that is
# missing (NoMethodError), raises, or answers outside the status vocabulary
# fails here. This pins the command registry to the dispatch surface; it is
# the test that would have caught a registry entry without a handler.
class TestEveryDocumentedCommand < Minitest::Test
  ROOT = File.expand_path("../..", __dir__)

  def test_every_offline_command_answers_a_well_formed_verdict
    state = Dir.mktmpdir
    Master::CLI::OFFLINE_COMMANDS.each do |command|
      next if command.start_with?("-") # -h/--help are flag spellings of help

      cli = Master::CLI.new(io: StringIO.new, provider: nil, voice: nil, root: ROOT,
                            state_dir: state, env: clean_env(state))
      code = nil
      _out, err = capture_io { code = cli.dispatch([command]) }
      assert_verdict(command, code, err)
    end
  ensure
    FileUtils.rm_rf(state)
  end

  private

  def assert_verdict(command, code, _err)
    if code.is_a?(Master::Result)
      assert Master::ReceiptSchema::STATUSES.include?(code.status),
             "#{command} answered #{code.status.inspect}"
    else
      # Finished commands answer their exit code (the verdict line went to
      # stderr); DIRECT commands answer a Result. Anything else — nil,
      # a string, an unmapped code — is a registry without a handler.
      assert Master::EXIT_CODES.value?(code), "#{command} answered #{code.inspect}"
    end
  end

  def clean_env(state)
    { "XDG_STATE_HOME" => state, "MASTER_TTS" => "0", "MASTER_PUBLIC_COMPUTE" => "0",
      "MASTER_START_GATEWAYS" => "0", "MASTER_AUTO_INSTALL_MODELS" => "0" }
  end
end
