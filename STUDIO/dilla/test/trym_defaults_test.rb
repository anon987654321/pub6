# frozen_string_literal: true

require_relative "../../repligen/test/minitest_helper"
require "json"

# TRYM3000 is one HTML file with inline JavaScript and CSS, and a person meets it
# through the defaults, not the sliders. Three things have gone wrong before and
# are worth holding still: the panel can drift from the engine (so it shows one
# number while the machine plays another), a boot piece can name a pattern key
# the tables do not carry (silence rather than a wrong note), and the master
# chain can drift into randomized saturation that reads as unusable. Boot
# selects a fixed playable style, so the panel contract is now sync-driven:
# every control is written from engine state at boot and mapped back on input.
#
# This reads the source as text and asserts they agree. It never runs
# the page: the sequencer is Tone.js and a browser, and the contract here is the
# boot state the sources declare, which is exactly what drifted.
class TestTrymDefaults < Minitest::Test
  ROOT = File.expand_path("../..", __dir__)
  # The page is one self-contained file: its styles and its application code
  # live inside trym.html, so the engine and the stylesheet are read from it.
  HTML = File.join(ROOT, "dilla", "trym", "trym.html")
  JS = HTML
  CSS = HTML
  TONE = File.join(ROOT, "dilla", "vendor", "tone", "Tone.min.js")
  DILLA_DATA = File.join(ROOT, "dilla", "data", "dilla.json")

  # The controls whose markup default must equal the engine's boot default.
  CONTROLS = %w[bpm pocket swing drive tape comp width reverb delay filter wobble vinyl crackle].freeze

  def js = @js ||= File.read(JS, encoding: "UTF-8").sub(/<script id="tone-vendor">.*?<\/script>/m, "")
  def html = @html ||= File.read(HTML, encoding: "UTF-8")
  def tone = @tone ||= File.read(TONE, encoding: "UTF-8")
  def css = @css ||= File.read(CSS, encoding: "UTF-8")
  def dilla_data = @dilla_data ||= JSON.parse(File.read(DILLA_DATA))

  def test_panel_controls_are_driven_by_engine_state_and_mapped_back
    CONTROLS.each do |name|
      assert_operator range_value(name), :>, 0,
                      "trym.html ##{name} is missing or has no usable range default"
      assert_includes js, "$id('#{name}').value=aud_.#{name};",
                      "trym.html ##{name} is not written from engine state at boot"
      assert_includes js, "id==='#{name}')aud_.#{name}=v;",
                      "moving ##{name} does not reach the engine state"
    end
    assert_includes js, "syncUIFromState();",
                    "boot must sync the panel from engine state after buildUI"
  end

  def test_there_are_two_kinds_of_preset_and_no_other_list
    assert_equal ["Sublevel", "Glass Transit", "Iron Bloom", "Tidal Lock", "Meridian", "Black Current"], preset_names("TECHNO_PRESETS")
    assert_equal ["Afterglow", "Sunday Loaf", "Crate Dust", "Loose Change", "Astral Journey", "Small Planets"], preset_names("HIPHOP_PRESETS")
    assert_includes js, "const PRESETS=[...TECHNO_PRESETS,...HIPHOP_PRESETS];"
    refute_match(/\bSTYLES\b|CLUB_PRESETS|applyMood|id="(?:styles|moods|style-select)"/, js)
    refute_match(/^'(?:eth|reg|afro|bossa|trap|drill|broken)-/, js, "a pattern from another genre is back")
  end

  def test_a_first_visit_opens_on_a_finished_piece
    assert_includes js, "buildPreset(PRESETS[0],{...session(),aud:FACTORY_AUDIO})"
    kick = boot_drum("club-hypnotic").fetch("k")
    assert_equal [0, 4, 8, 12], kick.each_index.select { |i| kick[i] > 0 }
    sections = js[/const CLUB_SECTIONS=\[(.*?)\n\];/m, 1]
    assert_equal 128, sections.scan(/bars:(\d+)/).flatten.sum(&:to_i)
    assert_includes js, "songBars(take.pat)"
  end

  def test_club_synthesis_uses_one_kick_and_shared_native_rumble
    assert_includes js, 'if(club&&pat.drumMachine==="club909")'
    assert_includes js, 'function createClubRumble'
    assert_includes js, 'if(!club)synths.bassSub.triggerAttackRelease'
    assert_includes js, 'opts.sampleGraph?.rumble?.hit(event.time,settings)'
    assert_includes js, 'liveGraph?.updateClub?.(aud_,pat_)'
    %w[kick-tune kick-decay rumble club-cutoff resonance].each { |id| assert_includes html, "id=\"#{id}\"" }
  end

  def test_hard_techno_drums_stay_on_the_floor
    %w[hate-pummel hate-grind].each do |pattern|
      kick = boot_drum(pattern).fetch("k")
      [0, 4, 8, 12].each { |step| assert_equal 1, kick[step] }
    end
  end

  def test_local_profile_and_clock_do_not_require_a_worker_or_fetch
    assert_includes js, "kick:Tone.mtof(24+Number(kit.kick.tune))"
    assert_includes js, 'const httpPage=location.protocol==="http:"||location.protocol==="https:";'
    assert_match(/const trymAudioProfileReady=!httpPage\|\|location\.origin==="null"\s*\?Promise\.resolve\(\)/, js)
    assert_includes js, 'if(!audioClockConfigured||st_.audioReset)'
    assert_includes js, 'Tone.setContext(new Tone.Context({context:native,clockSource:"timeout",lookAhead:.15,updateInterval:.025}));'
  end

  def test_ratchets_fit_before_the_next_humanized_step
    assert_includes js, "const nextStep=(stepIdx+1)%(opts.stepCount||16);"
    assert_includes js, "const ratchetSpan=Math.min(sixteenth,Math.max(0,nextTime-t));"
    assert_includes js, "const rt=t+r*(ratchetSpan/ratch);"
    assert_includes js, "stepCount:st_.stepCount"
    assert_includes js, "const limit=Math.min(.025,sixteenth/4);"
  end

  def test_trym_swing_uses_the_same_mpc_curve_as_dilla
    assert_includes js, "function swingOffsetSeconds(stepIdx,sixteenth,intensity,enabled)"
    assert_includes js, "if(!enabled||stepIdx%2===0)return 0;"
    assert_includes js, "const mpcSwing=50+Math.max(0,Math.min(100,Number(intensity)||0))*0.16;"
    assert_includes js, "const position=0.5+((mpcSwing-50)/16)*(2/3-0.5);"
    assert_includes js, "return (position-0.5)*sixteenth*2;"
    assert_includes js, "aud.swing*pocket*({k:.52,s:.15,c:.15,h:1,o:.85,b:.46,keys:.24,p:0}[lane]??1)"
    assert_includes js, "noteTime(\"b\")"
    assert_includes js, "noteTime(\"keys\")"
    assert_includes js, "noteTime(\"p\")"
    assert_includes js, "function compileStep("
    assert_includes js, "function playStep("
  end

  def test_variation_syncs_live_transport_state
    assert_includes js, "function randomize(){"
    assert_includes js, "sessionSeed=newSeed();"
    assert_includes js, "randomAt(sessionSeed,i,lane,121)"
    assert_includes js, "syncUIFromState();saveSession();"
    assert_includes js, "function randomizeFX(){"
    assert_includes js, "fxSeed=newSeed();"
    assert_includes js, "if(laneRoutes)refreshLaneFX();else st_.randomizeFxPending=true;"
  end
  private

  def range_value(name)
    match = html.match(/id="#{Regexp.escape(name)}"\s+type="range"[^>]*\bvalue="([\d.]+)"/)
    raise "trym.html has no range ##{name}" unless match

    match[1].to_f
  end

  def preset_names(list)
    block = js[/const #{list}=\[\n(.*?)\n\];/m, 1] or raise "no #{list}"
    block.scan(/"?name"?:"([^"]+)"/).flatten
  end

  def boot_drum(key)
    block = js[/const DRUM_PATTERNS=\{(.*?)\n\};/m, 1] or raise "no DRUM_PATTERNS table"
    row = block[/'#{Regexp.escape(key)}':tpP\(\{(.*?)\}\)/m, 1] or raise "no drum pattern #{key}"
    row.scan(/(\w+):\[([^\]]*)\]/).to_h do |lane, list|
      [lane, list.split(",").map { |value| value.strip.empty? ? 0.0 : value.to_f }]
    end
  end
end

# Regression coverage for the failure mode and the visible interaction states.
class TestTrymPlaybackRecovery < Minitest::Test
  ROOT = File.expand_path("../..", __dir__)
  JS = File.join(ROOT, "dilla", "trym", "trym.html")
  HTML = JS
  CSS = JS

  def html = File.read(HTML, encoding: "UTF-8")
  def js = File.read(JS, encoding: "UTF-8").sub(/<script id="tone-vendor">.*?<\/script>/m, "")
  def css = File.read(CSS, encoding: "UTF-8")

  def test_missing_tone_asset_reports_failure_and_disables_controls
    assert_includes js, 'if (!window.Tone)'
    assert_includes js, 'warning.setAttribute("role", "alert");'
    assert_includes js, 'document.body.prepend(warning);'
    assert_includes js, 'control.disabled = true;'
    assert_includes js, 'status.dataset.state = "audio";'
  end

  def test_play_button_reports_startup_and_exposes_a_retry_on_failure
    assert_includes js, 'playButton.textContent = "Starting…";'
    assert_includes js, 'playButton.textContent = "↻ Retry audio";'
    assert_includes js, 'st(`audio startup failed — ${detail}`);'
    assert_includes js, 'finally {'
  end

  def test_reverb_generation_failure_cannot_block_the_transport
    assert_includes js, "reverb unavailable; continuing without it:"
    assert_includes js, "revSend.gain.value=0;"
    assert_includes js, "return false;"
  end

  def test_reverb_failure_stays_bypassed_after_later_fx_updates
    assert_includes js, "graph.ready.then(ok=>{if(liveGraph!==graph)return;reverbReady=ok;if(Tone.getContext().rawContext===context)applyFX();}).catch("
    assert_includes js, "if(fxRev)fxRev.wet.value=reverbReady?1:0;"
    assert_includes js, "if(!reverbReady&&revSend)revSend.gain.value=0;"
  end

  def test_editorial_palette_and_install_metadata_agree
    assert_includes css, "--bg:#111211"
    assert_includes css, "--txt:#E5E3DB"
    assert_includes css, "--acc:#C3CCB5"
    assert_includes css, "--bg:#EAE8E1"
    assert_includes html, '<meta name="theme-color" content="#111211">'
    manifest = JSON.parse(File.read(File.join(File.dirname(HTML), "manifest.webmanifest")))
    assert_equal "#111211", manifest.fetch("theme_color")
    assert_equal "#111211", manifest.fetch("background_color")
  end

  def test_touch_controls_have_readable_sizes_and_a_clear_focus_state
    assert_includes css, 'button,select{'
    assert_includes css, '.machine_header'
    assert_includes css, '.track-ruler'
    assert_includes css, 'border-radius:6px'
    assert_includes css, 'min-height:40px'
    assert_includes css, ':focus-visible'
    assert_match(/@media\(max-width:700px\)/, css)
    assert_includes css, 'grid-template-columns:repeat(2,minmax(0,1fr))'
  end
end
