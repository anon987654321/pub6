# frozen_string_literal: true

require "minitest/autorun"

# pub5's generated THREE assets and Rails chat view were retired from MASTER.
# Verify the sole Rails face and the shared runtime embedding boundary.
class MasterWebFaceContractTest < Minitest::Test
  ROOT = File.expand_path("../..", __dir__)
  WEB = File.join(ROOT, "RAILS", "master")
  SHARED = File.join(ROOT, "RAILS", "__shared")

  def page = File.read(File.join(WEB, "index.html"))
  def particles = File.read(File.join(WEB, "particles.js"))
  def adapter = File.read(File.join(ROOT, "MASTER", "lib", "master", "web.rb"))

  def test_master_is_a_rails_application_with_one_runtime
    assert File.executable?(File.join(WEB, "bin/rails"))
    assert_includes File.read(File.join(WEB, "config.ru")), "run Rails.application"
    assert_includes File.read(File.join(WEB, "config/application.rb")), "< Rails::Application"
    assert_includes File.read(File.join(WEB, "config/routes.rb")), 'root "face#serve"'
    controller = File.read(File.join(WEB, "app/controllers/face_controller.rb"))
    assert_includes controller, "runtime.call(request.env)"
    assert_includes File.read(File.join(WEB, "config/initializers/master_runtime.rb")), "Master::Web.public_from_env"
  end

  def test_one_canonical_particle_renderer_with_preserved_identity
    refute File.exist?(File.join(ROOT, "MASTER", "web"))
    assert_includes page, 'src="particles.js"'
    assert_equal 1, page.scan(/particleRenderer\(document/).size
    assert_includes particles, "const count = 3800"
    assert_includes particles, "vec3 form = mix(mix(position, alternate.xyz, mask), aperture, signal)"
    assert_includes particles, "webglcontextlost"
    assert_includes particles, "state.signal"
    refute_includes page, "THREE.WebGLRenderer"
  end

  def test_the_face_distinguishes_activity_from_idle_motion_and_respects_preferences
    assert_includes page, "((turnBusy ? 1 : 0) - signal)"
    assert_includes page, "prefers-reduced-motion: reduce"
    assert_includes page, "signal = still ? 0 :"
    assert_includes page, "return lowPower ? 83 : active ? 32 : 83"
    assert_includes page, "clearTimeout(frameTimer); frameTimer = 0"
    assert_includes page, "if (paused || document.hidden) return"
    refute_includes page, "draw(now, true);\n    scheduleMask()"
    assert_includes page, "document.hidden"
    assert_equal 1, page.scan(/function tick\(/).size
  end

  def test_living_face_has_bounded_local_parallax_and_idle_breath
    assert_includes page, 'window.addEventListener("pointermove"'
    assert_includes page, 'window.addEventListener("deviceorientation", orient)'
    assert_includes page, 'await sensor.requestPermission() !== "granted"'
    assert_includes page, 'const clamp = n => Math.max(-1, Math.min(1, n))'
    assert_match(/const breath = 1 \+ \(still \? 0 : \.\d+ \* Math\.sin\(t \* 1\.35\)/, page)
    assert_includes page, 'gazeX + (targetX - gazeX) * ease'
    assert_includes particles, 'Math.cos(state.pitch || 0)'
    assert_includes particles, 'uniform float pitch;'
    assert_includes particles, 'gl.uniform1f(uniforms.pitch, state.pitch || 0)'
    assert_includes page, 'renderer.draw({ t, settle, turn, pitch, breath, signal: calm() ? 0 : signal, mask, ripple })'
  end

  def test_terminal_connection_is_explicit_and_keeps_token_out_of_history
    assert_includes page, 'requestTurn("/status")'
    assert_includes page, 'command.disabled = send.disabled = !ready'
    assert_includes page, 'history.push(line)'
    assert_includes page, 'line === "/quit" || line === "/exit"'
    assert_includes page, 'window.localStorage.getItem(preferenceKey)'
    assert_includes page, 'window.localStorage.setItem(preferenceKey, JSON.stringify({ motion: preferences.motion, language: preferences.language, voice: preferences.voice ? "on" : "off" }))'
    assert_equal 2, page.scan(/window\.localStorage\./).size
    refute_includes page, "sessionStorage"
    assert_includes page, 'fetch("/session"'
    assert_includes page, "authenticate(true)"
    assert_includes page, 'credentials: "same-origin"'
  end

  def test_idle_mask_shares_the_original_carriers_and_stops_for_activity
    assert_includes particles, "const masks = maskTargets()"
    assert_includes particles, "mask: masks[i]"
    assert_includes particles, "uniform float mask"
    assert_includes particles, "function idleMaskPhase(seconds)"
    assert_includes page, "const maskInterval = 90000"
    assert_includes page, "if (still || !canMorph()) maskStarted = null"
    assert_includes page, "!paused && !calm() && !embedded && !document.hidden && !turnBusy && !analyser"
    assert_includes page, "maskStarted === null && mask === 0"
    assert_includes page, "clearMaskTimer(); maskStarted = null"
  end

  def test_the_shell_keeps_plain_prompt_accessible_controls_and_local_speech
    assert_includes page, '<label for="command">%</label>'
    assert_includes page, 'aria-label="MASTER command"'
    assert_includes page, '<button id="mic" type="button" aria-pressed="false" hidden><span>Voice</span></button>'
    assert_includes page, 'aria-label="Camera preview, stays on this device"'
    refute_includes page, "battery-text"
    assert_includes page, 'aria-label="Read answers aloud"'
    assert_includes page, 'aria-label="Pause motion"'
    assert_includes page, 'src="speech.js"'
    assert_includes page, "ui-monospace"
    refute_match(/<pre id="wordmark"/, page)
  end

  def test_coherent_wave_and_local_terminal_type
    assert_includes particles, "Math.sin(4 * x + 6 * y + 2 * z - 1.7 * state.t)"
    refute_includes particles, "state.ripple * Math.sin(state.t * 1.5"
    assert_includes particles, "sin(4.0 * x + 6.0 * y + 2.0 * z - 1.7 * t)"
    assert_includes page, "const ripple = sway * Math.min(.035"
    assert_includes page, "JetBrainsMonoNerdFont-Regular.woff2"
    assert_includes page, "font-variant-ligatures: none"
  end

  def test_approved_face_composition_and_controls
    assert_includes page, "<h1>ai.brgen.no</h1>"
    refute_includes page, "<h1>MASTER</h1>"
    assert_includes page, 'font: 700 clamp(.9375rem, 2.8vw, 1.125rem)/1 "Helvetica Neue Pro", "Helvetica Neue", Helvetica, Arial, "Liberation Sans", sans-serif'
    assert_includes page, "letter-spacing: -.025em"
    assert_includes page, "background: var(--bg)"
    refute_includes page, "#080808", "the face paints its own background beside the token file"
    assert_includes page, "grid-template-rows: auto minmax(0, 1fr) auto"
    assert_includes page, "height: 100%; max-height: 860px"
    assert_includes page, "#command:placeholder-shown + #send { display: none; }"
    refute_includes page, "Focus terminal"
    assert_includes page, 'aria-controls="info-panel"'
    assert_includes page, 'aria-controls="settings-panel"'
    assert_includes page, 'id="settings-panel" aria-label="Settings" hidden'
    assert_includes page, "master0: preview; terminal not connected"
    assert_includes particles, "const y = 2 * (i + .5) / count - 1"
    assert_includes particles, "const radial = Math.sqrt(1 - y * y)"
    assert_includes particles, "if (front) z += .25 * nose - .19 * eye - .09 * mouth"
    assert_includes particles, "Math.floor(pixel * (.65 + p.seed)"
    refute_includes particles, "function headSurface(y, angle)"
    assert_includes particles, "Math.floor(width / 2"
    assert_includes particles, "gl_PointSize = dotSize"
    assert_includes particles, "gl.clearColor(0, 0, 0, 1)"
    refute_includes particles, "const grooves"
  end

  def test_boot_and_mic_preserve_layout_and_distinguish_hearing_from_delivery
    header = page[/<header>(.*?)<\/header>/m, 1]
    assert_equal ["mic"], header.scan(/<button id="([^"]+)"/).flatten
    assert_includes page, '#mic[data-hearing]::before'
    assert_includes page, '#mic[data-delivered]::before'
    assert_includes page, '<details id="boot-details" hidden><summary>Boot log</summary>'
    refute_includes page, 'id="boot-log"', "the terminal opens on its prompt"
    assert_includes page, 'if (result.output && result.status === "PASS") showBoot(result.output);'
  end

  def test_preview_cannot_become_the_operator_interface
    assert_includes adapter, 'when ["GET", "/preview"]'
    assert_includes adapter, "MASTER_WEB_EMBED_ORIGINS"
    assert_includes adapter, "frame-ancestors 'none'"
    assert_includes adapter, "connect-src 'none'"
    assert_includes adapter, "form-action 'none'"
    assert_includes adapter, "PERMISSIONS = %w[camera microphone"
    assert_includes adapter, "permissions_policy(preview: true)"
    assert_includes adapter, "preview || feature == 'magnetometer'"
    assert_includes page, 'const connected = runtime === "connected"'
    assert_includes page, "if (embedded || document.hidden || microphoneBusy || micStream) return"
    assert_includes page, "if (embedded || cameraBusy) return"
  end

  def test_both_rails_embeds_use_the_same_restricted_preview_and_full_page_link
    helper = File.read(File.join(SHARED, "app/helpers/shared/master_embed_helper.rb"))
    assert_includes helper, 'uri.path = "/preview"'
    assert_includes helper, "uri.query = nil"
    %w[shared/_master_embed.html.erb layouts/master_embed.html.erb].each do |name|
      view = File.read(File.join(SHARED, "app/views", name))
      assert_includes view, "master_web_url(autostart: true, embed: true)", name
      assert_includes view, 'sandbox="allow-scripts allow-popups allow-popups-to-escape-sandbox"', name
      assert_includes view, 'referrerpolicy="no-referrer"', name
      assert_includes view, 't("master.open_full")', name
      assert_includes view, "if master_preview_enabled?", name
      assert_includes view, 'allow="microphone', name # legacy service only
      refute_includes view, "allow-same-origin", name
    end
  end
end
