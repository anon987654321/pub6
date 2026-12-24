# frozen_string_literal: true

require_relative "helper"

class TestProcessGuard < Minitest::Test
  def with_lease
    Dir.mktmpdir do |dir|
      File.open(File.join(dir, "lock"), "w+") do |lease|
        assert lease.flock(File::LOCK_EX | File::LOCK_NB)
        yield dir, lease
      end
    end
  end

  def test_a_command_never_inherits_a_credential_from_the_parent
    previous = { "MASTER_TEST_TOKEN" => ENV["MASTER_TEST_TOKEN"], "MASTER_TEST_PLAIN" => ENV["MASTER_TEST_PLAIN"] }
    ENV["MASTER_TEST_TOKEN"] = "leak-me"
    ENV["MASTER_TEST_PLAIN"] = "visible"
    out, status = Master::ProcessRunner.capture(["/bin/sh", "-c", 'printf "%s|%s" "$MASTER_TEST_TOKEN" "$MASTER_TEST_PLAIN"'],
                                                cwd: Dir.pwd, timeout: 10)
    assert_equal 0, status
    assert_equal "|visible", out.strip, "a secret-shaped name is dropped; an ordinary name survives"
  ensure
    previous.each { |name, value| value ? ENV[name] = value : ENV.delete(name) }
  end

  def test_signal_after_the_group_leader_is_reaped_reports_nothing_left
    pid = Process.spawn("sh", "-c", "exit 0", pgroup: true)
    Process.wait(pid)
    refute Master::ProcessRunner.signal(pid, 0)
  end

  # Darwin can return EPERM before the exited group leader is reaped.
  def test_signal_treats_darwins_exited_group_error_as_nothing_left
    denied = ->(name, group) do
      assert_equal ["KILL", -123], [name, group]
      raise Errno::EPERM
    end
    Process.stub(:kill, denied) { refute Master::ProcessRunner.signal(123, "KILL") }
  end

  def test_exact_bytes_and_exit_status
    with_lease do |dir, lease|
      chunks = +"".b
      output, status = Master::ProcessRunner.guarded_capture(
        [{ "GUARD_FIXTURE" => "value" }, RbConfig.ruby, "-e", "puts ENV.fetch('GUARD_FIXTURE'); exit 7"],
        cwd: dir, timeout: 5, lease: lease
      ) { |chunk| chunks << chunk }
      assert_equal "value\n", output
      assert_equal output, chunks
      assert_equal 7, status
    end
  end

  def test_guard_reports_missing_executable_and_signal_distinctly
    with_lease do |dir, lease|
      output, status = Master::ProcessRunner.guarded_capture(
        [File.join(dir, "no-such-command")], cwd: dir, timeout: 5, lease: lease
      )
      assert_equal 127, status
      assert_includes output, "Errno::ENOENT"

      argv = [RbConfig.ruby, "-e", "Process.kill('KILL', Process.pid)"]
      _, status = Master::ProcessRunner.guarded_capture(argv, cwd: dir, timeout: 5, lease: lease)
      assert_equal 137, status
      _, status = Master::ProcessRunner.capture(argv, cwd: dir, timeout: 5)
      assert_equal 137, status
    end
  end

  def test_binary_output_is_preserved_and_success_is_not_lost
    with_lease do |dir, lease|
      chunks = +"".b
      output, status = Master::ProcessRunner.guarded_capture(
        [RbConfig.ruby, "-e", "STDOUT.binmode; STDOUT.write([0, 255, 10].pack(%q[C*]))"],
        cwd: dir, timeout: 5, lease: lease
      ) { |chunk| chunks << chunk }
      assert_equal 0, status
      assert_equal [0, 255, 10], chunks.bytes
      assert_equal "non-UTF-8 process output (3 bytes; base64):\nAP8K", output
    end
  end

  def test_output_sink_failure_cancels_and_reaps_child
    with_lease do |dir, lease|
      child = nil
      assert_raises(IOError) do
        Master::ProcessRunner.guarded_capture(
          [RbConfig.ruby, "-e", "STDOUT.sync = true; puts Process.pid; sleep 30"],
          cwd: dir, timeout: 5, lease: lease
        ) do |chunk|
          child = Integer(chunk)
          raise IOError, "fixture sink failure"
        end
      end
      assert child
      assert_raises(Errno::ESRCH) { Process.kill(0, child) }
    end
  end

  def test_leader_exit_with_descendant_pipe_does_not_pass
    with_lease do |dir, lease|
      output, status = Master::ProcessRunner.guarded_capture(
        [RbConfig.ruby, "-e", "fork { sleep 30 }; STDOUT.sync = true; puts 'leader'; exit! 0"],
        cwd: dir, timeout: 5, lease: lease
      )
      assert_equal 124, status
      assert_includes output, "output drain incomplete"
      assert_includes output, "leader"
    end
  end

  def test_continuous_descendant_output_does_not_extend_exit_drain
    with_lease do |dir, lease|
      started = Master::ProcessRunner.clock
      script = "fork { STDOUT.sync = true; loop { puts 'descendant'; sleep 0.05 } }; exit! 0"
      output, status = Master::ProcessRunner.guarded_capture(
        [RbConfig.ruby, "-e", script], cwd: dir, timeout: 10, lease: lease
      )
      assert_equal 124, status
      assert_includes output, "descendant"
      assert_operator Master::ProcessRunner.clock - started, :<, 6
    end
  end

  def test_cancellation_returns_within_the_deadline_and_a_small_grace
    with_lease do |dir, lease|
      started = Master::ProcessRunner.clock
      _output, status = Master::ProcessRunner.guarded_capture(
        [RbConfig.ruby, "-e", "STDOUT.sync = true; puts 'working'; sleep 30"], cwd: dir, timeout: 1, lease: lease
      )
      elapsed = Master::ProcessRunner.clock - started

      assert_equal 124, status
      assert_operator elapsed, :>=, 1, "cancellation waits for the deadline"
      assert_operator elapsed, :<, 5, "cancellation returns within the deadline and a small grace"
    end
  end

  def test_deadline_reaps_direct_child
    with_lease do |dir, lease|
      pid = nil
      output, status = Master::ProcessRunner.guarded_capture(
        [RbConfig.ruby, "-e", "STDOUT.sync = true; puts Process.pid; sleep 30"],
        cwd: dir, timeout: 1, lease: lease
      ) { |chunk| pid ||= Integer(chunk) }
      assert_equal 124, status
      assert_includes output, "deadline"
      assert pid
      assert_raises(Errno::ESRCH) { Process.kill(0, pid) }
    end
  end

  def test_parent_death_closes_pipe_and_retains_lease_until_cleanup
    Dir.mktmpdir do |dir|
      path = File.join(dir, "lock")
      marker = File.join(dir, "child")
      owner = fork_guarded_owner(path, marker, dir)
      child = wait_for_marker(marker)
      Process.kill("KILL", owner)
      Process.waitpid(owner)
      owner = nil
      assert_lease_held_then_released(path, child)
    ensure
      if owner
        Process.kill("KILL", owner)
        Process.waitpid(owner)
      end
    end
  end

  def fork_guarded_owner(path, marker, dir)
    fork do
      File.open(path, "w+") do |lease|
        lease.flock(File::LOCK_EX)
        Master::ProcessRunner.guarded_capture(
          [RbConfig.ruby, "-e", "trap('TERM') {}; File.write(ARGV[0], Process.pid); sleep 30", marker],
          cwd: dir, timeout: 15, lease: lease
        )
      end
    end
  end

  def wait_for_marker(marker)
    deadline = Master::ProcessRunner.clock + 5
    until File.file?(marker) && File.size(marker).positive?
      flunk "guarded child did not start" if Master::ProcessRunner.clock >= deadline
      sleep 0.02
    end
    Integer(File.read(marker))
  end

  def assert_lease_held_then_released(path, child)
    File.open(path, "r+") do |contender|
      refute contender.flock(File::LOCK_EX | File::LOCK_NB), "guardian released lease before cancellation"
      deadline = Master::ProcessRunner.clock + 8
      until contender.flock(File::LOCK_EX | File::LOCK_NB)
        flunk "guardian did not release lease" if Master::ProcessRunner.clock >= deadline
        sleep 0.02
      end
      assert_raises(Errno::ESRCH) { Process.kill(0, child) }
    end
  end
end
