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
      owner = fork do
        File.open(path, "w+") do |lease|
          lease.flock(File::LOCK_EX)
          Master::ProcessRunner.guarded_capture(
            [RbConfig.ruby, "-e", "trap('TERM') {}; File.write(ARGV[0], Process.pid); sleep 30", marker],
            cwd: dir, timeout: 15, lease: lease
          )
        end
      end
      deadline = Master::ProcessRunner.clock + 5
      until File.file?(marker) && File.size(marker).positive?
        flunk "guarded child did not start" if Master::ProcessRunner.clock >= deadline
        sleep 0.02
      end
      child = Integer(File.read(marker))
      Process.kill("KILL", owner)
      Process.waitpid(owner)
      owner = nil
      File.open(path, "r+") do |contender|
        refute contender.flock(File::LOCK_EX | File::LOCK_NB), "guardian released lease before cancellation"
        deadline = Master::ProcessRunner.clock + 8
        until contender.flock(File::LOCK_EX | File::LOCK_NB)
          flunk "guardian did not release lease" if Master::ProcessRunner.clock >= deadline
          sleep 0.02
        end
        assert_raises(Errno::ESRCH) { Process.kill(0, child) }
      end
    ensure
      if owner
        Process.kill("KILL", owner)
        Process.waitpid(owner)
      end
    end
  end
end
