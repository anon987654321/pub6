# frozen_string_literal: true

require "rbconfig"
require_relative "minitest_helper"
require_relative "../subprocess"

class TestStudioSubprocess < Minitest::Test
  def test_capture3_keeps_stdout_and_stderr_separate
    stdout, stderr, status = Studio::Subprocess.capture3(
      RbConfig.ruby, "-e", '$stdout.write("out"); $stderr.write("err")',
      timeout: 2,
      chdir: File.expand_path("../..", __dir__)
    )

    assert status.success?
    assert_equal "out", stdout
    assert_equal "err", stderr
  end

  def test_capture3_preserves_binary_streams
    child = '$stdout.binmode; $stderr.binmode; $stdout.write([0, 13, 10, 128, 255].pack("C*")); $stderr.write([255, 10].pack("C*"))'
    stdout, stderr, status = Studio::Subprocess.capture3(
      RbConfig.ruby, "-e", child, timeout: 2, binmode: true
    )

    assert status.success?
    assert_equal [0, 13, 10, 128, 255], stdout.bytes
    assert_equal [255, 10], stderr.bytes
    assert_equal Encoding::BINARY, stdout.encoding
    assert_equal Encoding::BINARY, stderr.encoding
  end

  def test_capture3_strips_malloc_stack_logging_without_mutating_parent
    previous = ENV["MallocStackLogging"]
    ENV["MallocStackLogging"] = "1"

    stdout, stderr, status = Studio::Subprocess.capture3(
      RbConfig.ruby, "-e", 'print ENV.keys.grep(/\\AMallocStackLogging/).join(",")',
      timeout: 2
    )

    assert status.success?, stderr
    assert_equal "", stdout
    assert_equal "1", ENV["MallocStackLogging"]
  ensure
    previous.nil? ? ENV.delete("MallocStackLogging") : ENV["MallocStackLogging"] = previous
  end

  def test_capture3_applies_environment_keyword
    stdout, stderr, status = Studio::Subprocess.capture3(
      RbConfig.ruby, "-e", 'print ENV.fetch("STUDIO_CAPTURE3_ENV")',
      timeout: 2,
      env: { "STUDIO_CAPTURE3_ENV" => "keyword" }
    )

    assert status.success?, stderr
    assert_equal "keyword", stdout
  end

  def test_capture3_preserves_positional_environment_hash_callers
    stdout, stderr, status = Studio::Subprocess.capture3(
      { "STUDIO_CAPTURE3_ENV" => "positional" },
      RbConfig.ruby, "-e", 'print ENV.fetch("STUDIO_CAPTURE3_ENV")',
      timeout: 2
    )

    assert status.success?, stderr
    assert_equal "positional", stdout
  end

  def test_capture3_rejects_two_environment_sources
    error = assert_raises(ArgumentError) do
      Studio::Subprocess.capture3(
        {}, RbConfig.ruby, "-e", "exit 0",
        timeout: 2,
        env: { "STUDIO_CAPTURE3_ENV" => "keyword" }
      )
    end

    assert_match(/environment supplied both positionally and by keyword/, error.message)
  end

  def test_output_at_exact_limits_is_not_truncated
    stdout, stderr, status = Studio::Subprocess.capture3(
      RbConfig.ruby, "-e", '$stdout.write("a" * 4096); $stderr.write("b" * 1024)',
      timeout: 2, stdout_limit: 4096, stderr_limit: 1024
    )

    assert status.success?
    assert_equal "a" * 4096, stdout
    assert_equal "b" * 1024, stderr
  end

  def test_stdout_overflow_terminates_the_group
    error = assert_raises(Studio::Subprocess::OutputLimitError) do
      Studio::Subprocess.capture3(
        RbConfig.ruby, "-e", '$stdout.sync = true; loop { print "a" * 4096 }',
        timeout: 5, stdout_limit: 4096
      )
    end

    assert_match(/stdout exceeded 4096 bytes/, error.message)
  end

  def test_stderr_overflow_terminates_the_group
    error = assert_raises(Studio::Subprocess::OutputLimitError) do
      Studio::Subprocess.capture3(
        RbConfig.ruby, "-e", '$stderr.sync = true; loop { warn "a" * 4096 }',
        timeout: 5, stderr_limit: 4096
      )
    end

    assert_match(/stderr exceeded 4096 bytes/, error.message)
  end

  def test_concurrent_output_does_not_deadlock
    stdout, stderr, status = Studio::Subprocess.capture3(
      RbConfig.ruby, "-e", 't = Thread.new { $stdout.write("a" * 65536) }; $stderr.write("b" * 65536); t.join',
      timeout: 2
    )

    assert status.success?
    assert_equal 65536, stdout.bytesize
    assert_equal 65536, stderr.bytesize
  end

  def test_deadline_still_applies_after_pipes_close
    assert_raises(Studio::Subprocess::TimeoutError) do
      Studio::Subprocess.capture3(
        RbConfig.ruby, "-e", '$stdout.close; $stderr.close; sleep 10', timeout: 0.2
      )
    end
  end

  def test_invalid_output_limits_are_rejected
    [0, -1, nil, 1.5].each do |limit|
      assert_raises(ArgumentError) do
        Studio::Subprocess.capture3(RbConfig.ruby, "-e", "exit 0", timeout: 2, stdout_limit: limit)
      end
    end
  end

  def test_deadline_covers_a_descendant_that_keeps_pipes_open
    child = "trap('TERM') {}; sleep 10"
    parent = "Process.spawn(#{RbConfig.ruby.dump}, '-e', #{child.dump}); puts 'leader exited'; exit 0"
    started = Process.clock_gettime(Process::CLOCK_MONOTONIC)

    error = assert_raises(Studio::Subprocess::TimeoutError) do
      Studio::Subprocess.capture3(
        RbConfig.ruby, "-e", parent,
        timeout: 0.2,
        chdir: File.expand_path("../..", __dir__)
      )
    end

    assert_match(/stdout/, error.message)
    assert_operator Process.clock_gettime(Process::CLOCK_MONOTONIC) - started, :<, 3.0
  end
end
