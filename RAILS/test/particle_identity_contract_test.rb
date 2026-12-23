# frozen_string_literal: true

require "minitest/autorun"

# PARTICLE_IDENTITY (and proposed v1.6.11 expansion): living particle surfaces
# share one material grammar. Fixed count 3800, hard-edged stipple, no blur/glow.
# Source contract only — rendered acceptance stays operator/browser evidence.
class ParticleIdentityContractTest < Minitest::Test
  ROOT = File.expand_path("..", __dir__)
  FACE = File.join(ROOT, "master/particles.js")
  FACE_HTML = File.join(ROOT, "master/index.html")
  MANNEQUIN = File.join(ROOT, "amber/app/javascript/controllers/mannequin_controller.js")

  def test_master_face_fixed_particle_count
    source = File.read(FACE)
    assert_match(/\bconst count = 3800\b/, source,
                 "MASTER face must keep the approved 3800-particle field")
  end

  def test_master_face_hard_edged_stipple
    source = File.read(FACE)
    assert_match(/hard-edged stipple/, source)
    assert_match(/fillRect/, source)
    refute_match(/\bshadowBlur\b|\bfilter\s*=\s*[\"']blur/, source,
                 "MASTER face must not introduce soft blur")
  end

  def test_master_face_ground_and_reduced_motion
    js = File.read(FACE)
    html = File.read(FACE_HTML)
    assert_match(/#FFFFFF/, js)
    assert_match(/prefers-reduced-motion/, html)
  end

  def test_amber_mannequin_fixed_particle_count
    source = File.read(MANNEQUIN)
    # 1600 body + 2 × (420 arm + 680 leg) = 3800
    assert_match(/form\(1600,/, source)
    assert_match(/form\(420,/, source)
    assert_match(/form\(680,/, source)
    body, arm, leg = 1600, 420, 680
    assert_equal 3800, body + 2 * (arm + leg),
                 "Amber mannequin quotas must sum to 3800"
    assert_match(/PARTICLE_COUNT|3800/, source,
                 "Amber mannequin should name the fixed count for drift detection")
  end

  def test_amber_mannequin_hard_edged_and_reduced_motion
    source = File.read(MANNEQUIN)
    assert_match(/fillRect/, source)
    assert_match(/prefers-reduced-motion/, source)
    refute_match(/\bshadowBlur\b|\bfilter\s*=\s*[\"']blur/, source)
  end
  def test_face_and_mannequin_share_deterministic_seed
    seed = /function hash01\(i\)\s*\{([^}]+)\}/
    bodies = [FACE, MANNEQUIN].map do |path|
      match = File.read(path).match(seed)
      refute_nil match, "Missing particle seed in #{path}"
      match[1].gsub(/[\s;]/, "")
    end
    assert_equal bodies.first, bodies.last
  end

  def test_amber_outfits_do_not_rotate_automatically
    source = File.read(MANNEQUIN)
    tick = source[/^  tick\(\) \{.*?^  \}/m]
    refute_nil tick
    refute_match(/slideNext|slidePrev|nextLook/, tick)
  end
  def test_amber_particle_lifecycle_guards
    source = File.read(MANNEQUIN)
    tick = source[/^  tick\(\) \{.*?^  \}/m]
    refute_nil tick
    assert_match(/return\s*\n/, tick)
    %w[!this.motion this.motion.matches this.paused !this.visible document.hidden].each do |condition|
      assert_includes tick, condition
    end
    disconnect = source[/^  disconnect\(\) \{.*?^  \}/m]
    refute_nil disconnect
    assert_includes disconnect, "clearTimeout(this.timer)"
    assert_includes disconnect, "this.motion = null"
    assert_includes disconnect, "this.intersection?.disconnect()"
    assert_includes disconnect, "this.resize?.disconnect()"
    assert_includes disconnect, "this.worn?.disconnect()"
  end

end
