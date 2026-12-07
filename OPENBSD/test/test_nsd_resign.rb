# frozen_string_literal: true

require "minitest/autorun"
require "tmpdir"
load File.expand_path("../mirror/usr/local/bin/nsd-resign", __dir__)

class NsdResignTest < Minitest::Test
  def test_existing_apply_lock_is_not_taken_over
    Dir.mktmpdir do |dir|
      lock = File.join(dir, "apply.lock")
      Dir.mkdir(lock, 0o700)
      owner = File.join(lock, "owner")
      File.write(owner, "pid=#{Process.ppid} started=fixture\n")

      refute acquire_apply_lock(lock)
      refute acquire_apply_lock(lock, parent_pid: Process.ppid.to_s)
      refute acquire_apply_lock(lock, parent_pid: "0", delegated: true)
      assert acquire_apply_lock(lock, parent_pid: Process.ppid.to_s, delegated: true)
      assert_equal "pid=#{Process.ppid} started=fixture\n", File.read(owner)
    end
  end

  def test_key_continuity_uses_complete_rdata
    ksk = dnskey_records("example.org. 3600 IN DNSKEY 257 3 13 YQ==\n").first
    zsk = dnskey_records("example.org. 3600 IN DNSKEY 256 3 13 Yg==\n").first
    other = dnskey_records("example.org. 3600 IN DNSKEY 257 3 13 Yw==\n").first

    Dir.mktmpdir do |dir|
      signed = File.join(dir, "example.org.zone.signed")
      File.write(signed, "placeholder for native parser fixture")
      candidates = [ksk.merge(path: "old-ksk"), zsk.merge(path: "old-zsk"), other.merge(path: "new-ksk")]
      stub(:key_files_for, candidates) do
        stub(:published_keys, [ksk, zsk]) do
          assert_equal %w[old-ksk old-zsk], keys_for("example.org", signed)
        end
        stub(:published_keys, [other.merge(rdata: "unknown"), zsk]) do
          assert_empty keys_for("example.org", signed)
        end
      end
      stub(:native_output, "") do
        assert_raises(IOError) { published_keys(signed) }
      end
    end
  end

  def test_serial_ordering
    assert_equal 2026120702, next_serial(2026120701, 2026120701)
    assert_equal 2026120801, next_serial(2026120801, 2026120701)
    assert_equal 2026120703, next_serial(2026120701, 2026120702)
    assert_equal 0, next_serial(0xffffffff, 0xffffffff)
    assert_equal 1, next_serial(1, 0xffffffff)
    assert_raises(ArgumentError) { next_serial(1 << 31, 0) }
    assert_equal 42, next_serial(42, nil)
  end

  def test_native_soa_parser_rejects_missing_ambiguous_and_invalid_serials
    valid = "example.org. 3600 IN SOA ns.example.org. hostmaster.example.org. 2026120701 1800 900 604800 86400\n"
    stub(:native_output, valid) { assert_equal 2026120701, soa_serial("zone") }
    ["", valid * 2, valid.sub("2026120701", "4294967296")].each do |output|
      stub(:native_output, output) { assert_raises(ArgumentError) { soa_serial("zone") } }
    end
  end
end
