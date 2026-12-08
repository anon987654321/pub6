# frozen_string_literal: true

require "minitest/autorun"
require "tmpdir"
require_relative "../lib/master/process_runner"

class TestProcessGuard < Minitest::Test
  def with_lease
    Dir.mktmpdir do |dir|
      File.open(File.join(dir, "lock"), "w+") do |lease|
        assert lease.flock(File::LOCK_EX | File::LOCK_NB)
        yield dir, lease
      end
    end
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
      owner = spawn_lease_owner(dir, path, marker)
      wait_for_marker(marker, 5)
      child = Integer(File.read(marker))
      Process.kill("KILL", owner)
      Process.waitpid(owner)
      owner = nil
      File.open(path, "r+") do |contender|
        refute contender.flock(File::LOCK_EX | File::LOCK_NB), "guardian released lease before cancellation"
        wait_for_lease(contender, 8)
        assert_raises(Errno::ESRCH) { Process.kill(0, child) }
      end
    ensure
      if owner
        Process.kill("KILL", owner)
        Process.waitpid(owner)
      end
    end
  end

  # The owner process holds the lease while guarding a sleeping child.
  def spawn_lease_owner(dir, path, marker)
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

  def wait_for_marker(marker, seconds)
    deadline = Master::ProcessRunner.clock + seconds
    until File.file?(marker) && File.size(marker).positive?
      flunk "guarded child did not start" if Master::ProcessRunner.clock >= deadline
      sleep 0.02
    end
  end

  def wait_for_lease(contender, seconds)
    deadline = Master::ProcessRunner.clock + seconds
    until contender.flock(File::LOCK_EX | File::LOCK_NB)
      flunk "guardian did not release lease" if Master::ProcessRunner.clock >= deadline
      sleep 0.02
    end
  end
end
