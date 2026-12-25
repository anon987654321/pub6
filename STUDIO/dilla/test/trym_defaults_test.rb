# frozen_string_literal: true

require_relative "../../repligen/test/minitest_helper"
require "json"

# TRYM3000 is one HTML file with inline JavaScript and CSS, and a person meets it
# through the defaults, not the sliders. Three things have gone wrong before and
# are worth holding still: the panel can drift from the engine (so it shows one
# number while the machine plays another), a boot style can name a pattern key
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
  # live inside dilla.html, so the engine and the stylesheet are read from it.
  HTML = File.join(ROOT, "dilla", "dilla.html")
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
                      "dilla.html ##{name} is missing or has no usable range default"
      assert_includes js, "$id('#{name}').value=aud_.#{name};",
                      "dilla.html ##{name} is not written from engine state at boot"
      assert_includes js, "id==='#{name}')aud_.#{name}=v;",
                      "moving ##{name} does not reach the engine state"
    end
    assert_includes js, "syncUIFromState();",
                    "boot must sync the panel from engine state after buildUI"
  end

  def test_boot_patterns_exist_in_the_tables
    filter = js[/const bootStyleCandidates=PRESETS\.filter\(style=>\{(.*?)\n\}\);/m, 1] or
             raise "no boot style filter in trym.js"
    assert_includes filter, "DRUM_PATTERNS[style.d]"
    assert_includes filter, "BASS_PATS[style.b]"
    assert_includes filter, "KEYS_PATS[style.k]"
    assert_includes filter, "PAD_PATS[style.p]"
    assert_includes filter, "some(hit=>hit>0)",
                    "the boot filter must reject silent drum rows"
    assert_includes filter, "bass.some(note=>note)&&keys.some(note=>note&&note!==0)&&pads.some(note=>note&&note!==0)",
                    "the boot filter must reject silent bass, keys and pads rows"
    assert_includes js, 'const bootStyle=bootStyleCandidates.find(style=>style.preset===OPENING_TRACK.browser.d);'
  end

  def test_club_default_is_a_full_arrangement
    # The two club presets that sat outside the 126-130 BPM industrial window left the menu;
    # their drum grids stay as lane patterns, and the four-on-the-floor test below still holds them.
    assert_includes js, 'const TECHNO_KEEP=["Pressure Print","Submarine Divorce"];'
    kick = boot_drum("club-hypnotic").fetch("k")
    assert_equal [0, 4, 8, 12], kick.each_index.select { |i| kick[i] > 0 }
    assert_includes js, "pocket:0,bpm:138,swing:0,drive:38"
    assert_includes js, 'drumMachine:"club909"'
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

  def test_industrial_techno_remains_a_first_class_style
    assert_includes js, 'const TECHNO_KEEP=["Pressure Print","Submarine Divorce"];'
    assert_includes js, '{n:"Concrete Soul",g:"Soul"'
    %w[hate-pummel hate-grind].each do |pattern|
      kick = boot_drum(pattern).fetch("k")
      [0, 4, 8, 12].each { |step| assert_equal 1, kick[step] }
    end
    assert_includes js, "...clubPrint(style.d),swing:0,pocket:0"
    assert_includes js, "const swing=(lane,i)=>club?0:"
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
    assert_includes js, "const swing=(lane,i)=>club?0:swingOffsetSeconds(i,sixteenth,aud.swing*pocket*((DILLA_LANE_SWING[pat.d]||DILLA_LANE_SWING.default)[lane]??1),opts.addSwing);"
    assert_includes js, "default:{k:.52,s:.15,c:.15,h:1,o:.85,b:.46,keys:.24,p:0}"
    assert_includes js, "noteTime(\"b\")"
    assert_includes js, "noteTime(\"keys\")"
    assert_includes js, "noteTime(\"p\")"
    assert_includes js, "function compileStep("
    assert_includes js, "function playStep("
  end

  def test_randomize_and_style_presets_sync_live_transport_state
    assert_includes js, "function randomize(){"
    assert_includes js, "sessionSeed=seed;"
    assert_includes js, "randomAt(seed,i,lane,5)"
    assert_includes js, "PRESETS.filter(s=>styleRespectsLocks(s,pat_,locked))"
    assert_includes js, "syncUIFromState();saveSession();"
    assert_includes js, "function randomizeFX(){"
    assert_includes js, "fxSeed=newSeed();"
    assert_includes js, "if(laneRoutes)refreshLaneFX();else st_.randomizeFxPending=true;"
  end
  # A first visit opens on a slow, lush piece, not the club track. The operator
  # called the club opening unusable; the club path stays one click away.
  def test_a_first_visit_opens_on_a_slow_lush_piece_not_the_club_track
    assert_includes js, 'const bootPreset=PRESETS.find(p=>p.n==="Splinter Moon");'
    assert_includes js, "else loadPreset(bootPreset);}catch(e)"
    refute_includes js, "else restoreSession(buildClubPreset(clubPreset(bootStyle.preset)"
    moon = js[/const HIPHOP_PRESETS=\[(.*?)\n\]/m, 1][/\{n:'Splinter Moon'[^\n]*/]
    bpm = moon[/bpm:\[(\d+),(\d+)\]/, 1].to_i

    assert_includes js, 'const industrialPreset=PRESETS.find(p=>p.n==="Concrete Soul");'
    assert_operator bpm, :<=, 90, "the opening piece is slow"
    assert_includes js, "$id('club-preset').addEventListener('click',()=>{\n  loadPreset(industrialPreset);"
  end

  def test_there_are_two_kinds_of_preset_and_no_other_list
    assert_includes js, "const PRESETS=[...TECHNO_PRESETS,...HIPHOP_PRESETS];"
    hiphop = js[/const HIPHOP_PRESETS=\[(.*?)\n\]/m, 1].scan(/\{n:'([^']+)'/).flatten
    assert_equal ["Evening Canon", "Splinter Moon", "Afterglow", "Concrete Knock", "Choir Loft"], hiphop
    refute_match(/\bSTYLES\b|applyMood|id="(?:styles|moods|style-select)"/, js)
  end

  def test_held_tune_notes_sit_with_their_chords
    keys = { "C" => 0, "D" => 2, "E" => 4, "F" => 5, "G" => 7, "A" => 9, "B" => 11 }
    pitch = ->(name) { (keys.fetch(name[0]) + { "#" => 1, "b" => -1 }.fetch(name[1], 0)) % 12 }
    mirror.fetch("pieces").each do |piece|
      chords = piece.fetch("segments").flat_map do |segment|
        [[segment.fetch("bass"), *segment.fetch("keys")].map(&pitch)] * segment.fetch("steps")
      end
      assert_operator piece.fetch("tune").map(&:first).max, :<, chords.size, piece.fetch("id")
      piece.fetch("tune").select { |_, _, length| length >= 4 }.each do |step, note, _|
        chord = chords.fetch(step)
        assert chord.include?(pitch[note]) || !chord.include?((pitch[note] - 1) % 12), "#{piece.fetch('id')}: #{note} at #{step} rubs"
      end
    end
  end

  # Both engines play the scores owned by dilla.rb. The page carries a copy because it must
  # work as one file; a stale copy means someone edited one engine and not the other.
  def test_both_engines_play_the_same_pieces
    load File.join(ROOT, "dilla", "dilla.rb") unless defined?(Dilla)
    assert_equal js, Dilla.mirrored_page(js), "run: ruby dilla.rb mirror"
    presets = js[/const HIPHOP_PRESETS=\[(.*?)\n\]/m, 1].scan(/\{n:'([^']+)'.*?,d:'([^']+)',b:'([^']+)'/)
    assert_equal presets.sort, mirror.fetch("pieces").map { |piece| piece.values_at("title", "browser_drums", "harmony") }.sort
    assert_equal 11, %w[piece techno].sum { |source| Dilla.progressions.count { |row| row["source"] == source } }
  end

  def mirror = (load File.join(ROOT, "dilla", "dilla.rb") unless defined?(Dilla); Dilla.mirror_data)

  def test_drums_and_grooves_match_dilla
    mirror.fetch("pieces").map { |piece| piece.values_at("browser_drums", "drums", "groove") }.each do |id, drums, groove|
      kick = Array.new(16, 0)
      dilla_data.dig("drum_patterns", drums, "kick").each { |step, level| kick[step] = level }
      assert_equal kick, boot_drum(id).fetch("k"), id
      profile = dilla_data.dig("groove_profiles", groove)
      late = js[/const DILLA_GROOVES=\{.*?'#{id}':\{k:.*?,s:\[(-?\d+)/m, 1].to_i
      assert_equal profile.dig("nudge", "snare") + profile.fetch("drag_ms"), late, id
    end
  end

  # Moog bass under every hip-hop piece, and only voices the two producers are known to have owned.
  def test_hiphop_pieces_play_the_producers_synths
    mirror.fetch("pieces").flat_map { |piece| piece.fetch("voices").values }.uniq.each do |id|
      assert mirror.fetch("voices").key?(id) || js.match?(/["{,]#{id}"?:\{/), id
    end
    assert_includes js, 'instruments.bass.setPatch(clubMode?"club_bass":"voyager_bass")'
  end

  # Hip-hop pieces once inherited whatever techno had left behind, and the tape,
  # console and phase stages were switched off for the written tracks.
  def test_every_preset_plays_through_the_full_desk
    assert_includes js, "const [keysVoice,padsVoice]=PIECE_VOICES[style.k]"
    assert_includes js, "...SOUL_AUDIO,...SOUL_PRINTS[style.d],...LEGACY_PRINTS[style.print]"
    assert_includes js, "const masterWear=createRecordingStage(ctx,labOut,\"master\");"
    desk = js[/const (?:DESK)=\{(.*?)\};/, 1].scan(/(\w+):(\d+)/).to_h.transform_values(&:to_i)
    %w[console phase sampler motion drumSonitex drumVcs tape].each { |stage| assert_operator desk.fetch(stage), :>=, 50, stage }
    lab = js[/const LAB=\{(.*?)\};/, 1].scan(/(\w+):(\d+)/)
    assert_equal 9, lab.size
    lab.each { |stage, amount| assert_operator amount.to_i, :>, 0, stage }
    scores = js[/const TRACK_SCORES=\[(.*?)\n\];/m, 1]
    refute_match(/"console":0/, scores)
  end

  # The bug this holds still: initAudio() ended with randomizeFX(), so every
  # load rolled 2–5 effects per bus plus 3–8 on the master from a pool that
  # reaches Chebyshev 30, Distortion 0.8, BitCrusher 2 bits and PitchShift ±12
  # — at wet. A bad roll produced a crushed, detuned master, which read as
  # "unusable and inaudible". The boot must now install one fixed chain.
  def test_html_loads_tone_before_the_inlined_engine
    embedded = html[/<script id="tone-vendor">\n\/\*.*?\*\/\n(.*?)\n<\/script>/m, 1]
    assert_equal tone, embedded, "embedded Tone.js must match the pinned vendor exactly"
    assert_includes html, File.read(File.join(File.dirname(TONE), "LICENSE.md")).strip
    refute_match(/<script[^>]*\bsrc=/i, html)
    tone_at = html.index('<script id="tone-vendor">')
    engine_at = html.index("<script>\n")
    refute_nil engine_at
    assert_operator tone_at, :<, engine_at
    assert_operator engine_at, :>, html.index('id="main-content"')
  end

  def test_playback_is_available_without_an_onboarding_gate
    assert_includes html, 'id="play"'
    refute_includes js, "welcome-start"
    refute_includes js, "dismissWelcome"
  end

  def test_panic_resets_visual_and_transport_handles_for_a_clean_restart
    panic = js[/\$id\('panic'\)\.addEventListener\('click',\(\)=>\{(.*?)\n\}\);/m, 1]
    refute_nil panic
    assert_includes panic, "st_.rafId=null;"
    assert_includes panic, "pauseClock();"
  end

  def test_percussion_synthesizers_receive_their_correct_tonejs_arguments
    assert_includes js, "synths.kickClk.triggerAttackRelease(hitGate(thirtySecond),rt,vl*0.3)"
    assert_includes js, "synths.snare.triggerAttackRelease(hitGate(eighth),rt,vl)"
    assert_includes js, "synths.clap.triggerAttackRelease(hitGate(sixteenthDuration),rt,vl)"
    assert_includes js, "synths.snareRng.triggerAttackRelease(pitch.snareRing*pitchShift,hitGate(sixteenthDuration),rt,vl*0.5)"
    assert_includes js, "synths.hat.triggerAttackRelease(pitch.hat*pitchShift,hitGate(Math.min(sixteenthDuration*.5,.06))*"
    assert_includes js, "synths.open.triggerAttackRelease(pitch.open*pitchShift,hitGate(club?sixteenth*"
    assert_includes js, %q{function createDrumBank(ctx,profile,connect,machine="tr808")}
    assert_includes js, "...createDrumRouter(Tone.getContext().rawContext,p,Tone.connect,patches.drumMachine"
  end

  def test_keyboard_shortcuts_work_from_range_controls
    handler = js[/function handleKeys\(e\)\{(.*?)(?=\n\/\/ One gesture)/m, 1] or raise "no handleKeys"
    assert_includes handler, "$id('play').click()"
    assert_includes handler, "toggleTrackMute"
    refute_includes handler, "if(e.target.tagName==='INPUT'||e.target.tagName==='SELECT')return;"
    assert_includes html, %q{<select id="track-preset">}, "the preset list must stay a native, keyboard-ready select"
  end

  def test_advertised_shortcuts_dispatch_directly
    handler = js[/function handleKeys\(e\)\{(.*?)(?=\n\/\/ One gesture)/m, 1] or raise "no handleKeys"
    { "p" => "play", "s" => "stop", "r" => "random", "e" => "export", "l" => "layout", "t" => "theme" }.each do |key, control|
      assert_includes handler, "k==='#{key}'&&!e.repeat){e.preventDefault();$id('#{control}').click();}"
    end
  end

  def test_sliders_update_without_trailing_debounce
    assert_includes js, "let fxUpdateFrame=null;"
    assert_includes js, "out.textContent=Math.round(v)"
    assert_includes js, "scheduleFXUpdate()"
    refute_match(/const handler=debounce\(\(\)=>\{\s*const v=parseFloat\(inp.value\)/, js)
  end

  def test_canvas_dimensions_are_not_measured_in_the_visual_frame_loop
    body = js[/function updateVisuals\(\)(.*?)\n\}/m, 1] or raise "no updateVisuals"
    refute_includes body, "resizeVizCanvas()"
    assert_includes js, "window.addEventListener(\"resize\",resizeVizCanvas"
    assert_includes body, ">=50"
  end

  def test_transport_callback_defers_visual_work_to_one_animation_loop
    body = js[/function scheduleLoop\(time\).*?(?=\nlet stepUiByIndex)/m] or raise "no scheduleLoop"
    refute_includes body, "analyser.getValue()"
    refute_includes body, "requestAnimationFrame"
    assert_includes body, "st_.uiDirty=true"

    assert_includes js, "function updateVisuals()"
    refute_includes js, "function updateVU()"
    refute_includes js, "function drawViz()"
  end

  def test_audio_context_resume_is_invoked_directly_in_trusted_click_handlers
    play = js[/\$id\('play'\)\.addEventListener\('click',async\(\)=>\{(.*?)\n\}\);/m, 1]
    refute_nil play
    assert_match(/const activationPromise=startToneFromGesture\(\);\s*await startPlayback\(activationPromise\);/, play)
    assert_includes js, "async function initAudio(activationPromise)"
  end

  def test_opaque_origins_do_not_abort_cross_tab_or_theme_storage_startup
    assert_match(/let bc=null;\s*try\{\s*if\("BroadcastChannel"in window\)bc=new BroadcastChannel\("trym"\);?\s*\}catch\(error\)\{/, js)
    assert_includes js, "function readStorage(key){try{return window.localStorage.getItem(key)}catch(error){return null}}"
    assert_includes js, "function writeStorage(key,value){try{window.localStorage.setItem(key,value);return true}catch(error){return false}}"
    assert_includes js, "function removeStorage(key){try{window.localStorage.removeItem(key);return true}catch(error){return false}}"
    assert_includes js, "writeStorage('trym_theme',st_.theme)"
    assert_includes js, "const savedTheme=readStorage('trym_theme')||'dark';"
    assert_equal 3, js.scan(/window\.localStorage\./).size,
                 "every storage access must remain inside one guarded helper"
  end

  def test_tone_default_context_is_lazy_until_first_audio_request
    assert_includes tone, "Destination:()=>w().destination"
    assert_includes tone, "Draw:()=>w().draw"
    assert_includes tone, "Listener:()=>w().listener"
    assert_includes tone, "Master:()=>w().destination"
    assert_includes tone, "Transport:()=>w().transport"
    assert_includes tone, "context:()=>w()"
    refute_includes tone, "const xm=w().transport;const wm=w().destination,bm=w().destination;const Tm=w().listener;const Sm=w().draw;const km=w();"
  end

  def test_trym_does_not_construct_tone_audio_worklet_reverbs
    refute_match(/Tone\.(?:Freeverb|JCReverb)/, js,
                 "both reverbs instantiate FeedbackCombFilter AudioWorklets, which fail on blob:null origins")
    refute_match(/['"](?:Freeverb|JCReverb)['"]/, js)
    refute_match(/case'(?:Freeverb|JCReverb)'/, js)
  end

  def test_opaque_origin_uses_non_blob_transport_clock
    assert_includes js, 'Tone.setContext(new Tone.Context({context:native,clockSource:"timeout",lookAhead:.15,updateInterval:.025}));'
  end

  def test_audio_context_is_created_before_resume_inside_the_user_gesture
    assert_includes js, 'function startToneFromGesture(){'
    play = js[/\$id\('play'\)\.addEventListener\('click',async\(\)=>\{(.*?)\n\}\);/m, 1]
    refute_nil play
    assert_includes play, "const activationPromise=startToneFromGesture();"
    refute_includes js, "Tone.Transport.scheduleRepeat"
    assert_includes js, "startClock();"
    assert_includes js, "pauseClock();"
  end

  def test_transport_callback_uses_numeric_note_durations
    body = js[/function triggerNotes\(.*?(?=\nfunction scheduleLoop)/m] or raise "no triggerNotes"
    refute_match(/triggerAttackRelease\([^;]*['"](?:8n|2n|16n|32n)['"]/, body,
                 "musical duration strings must not be parsed inside scheduled callbacks")
    %w[eighth thirtySecond sixteenthDuration half].each do |duration|
      assert_includes body, duration
    end
  end

  def test_live_and_offline_audio_graphs_do_not_require_audio_worklets
    refute_includes js, "Tone.FrequencyShifter",
                    "FrequencyShifter loads an AudioWorklet from a blob URL and fails on opaque origins"
    refute_includes js, "new Tone.PitchShift",
                    "PitchShift is excluded from the bounded random FX pool"
  end

  def test_randomized_fx_are_bounded_and_do_not_allocate_unused_master_effects
    assert_includes js, "function createRandomFX(seed,bpm)"
    assert_includes js, "const num=1+Math.floor(random()*2);"
    assert_includes js, "const wet=.15+random()*.35;"
    assert_includes js, "function refreshLaneFX("
  end

  def test_boot_installs_a_fixed_chain_and_never_randomizes
    assert_includes js, "const effects=seed==null?createDefaultFX(aud.bpm):createRandomFX(seed,aud.bpm);"
    assert_includes js, "const graph=liveGraph=createAudioGraph(aud_,mix_,fxSeed,{patches:pat_});"
    assert_match(/fxSeed\s*=\s*null/, js)
  end

  def test_every_default_fx_parameter_is_a_literal_so_boots_are_repeatable
    body = js[/function createDefaultFX\(bpm\)\{(.*?)\n\}/m, 1] or raise "no createDefaultFX"
    refute_includes body, "Math.random"
    refute_match(/\brnd\(/, body)
    assert_includes js, "const rev=new Tone.Reverb(2.4+profileReverbDecay());"
    %w[Tone.Chorus Tone.Distortion Tone.StereoWidener].each do |fx|
      assert_includes body, fx
    end
    assert_includes js, "new Tone.FeedbackDelay("
  end

  def test_trym_tonejs_adapter_reuses_declared_dilla_kit_voice_and_rig
    profile = dilla_data.fetch("tonejs_profiles").fetch("trym")
    source = profile.fetch("source")

    assert_equal "kit_break", source.fetch("kit")
    assert_equal "prophet_5", source.fetch("voice")
    assert_equal "basement", source.fetch("rig")
    assert dilla_data.fetch("kits").key?(source.fetch("kit"))
    assert dilla_data.fetch("voices").key?(source.fetch("voice"))
    assert dilla_data.fetch("rigs").key?(source.fetch("rig"))
    %w[kick snare clap hat openhat bass keys pads].each do |lane|
      assert profile.fetch("tone").key?(lane), "Tone.js adapter is missing #{lane}"
    end
    assert_includes js, 'fetch(location.pathname==="/studio/machine"?"/data/dilla.json":"./data/dilla.json"'
    assert_includes js, "function resolveTRYMAudioProfile(data)"
    assert_includes js, "TRYM_AUDIO_FALLBACK"
  end

  def test_live_and_offline_use_the_same_profile_driven_instrument_builder
    assert_includes js, "new Tone.PolySynth({voice:Tone.FMSynth"
    assert_includes js, "maxPolyphony:Math.max(16,t.keys.max_polyphony)"
    assert_includes js, "maxPolyphony:Math.max(24,t.pads.max_polyphony)"
    assert_includes js, "const instruments=createToneInstruments(patches);"
    assert_includes js, "const graph=liveGraph=createAudioGraph(aud_,mix_,fxSeed,{patches:pat_});"
    assert_includes js, "const graph=createAudioGraph(aud_,mix_,take.fxSeed,{offline:true,duration:len+leadIn,patches:take.pat});"
    assert_equal 2, js.scan(/createToneInstruments\(patches(?:=\{\})?\)/).size
  end

  def test_harmony_timeline_scrolls_only_its_own_row
    refute_includes js, "item.scrollIntoView",
                    "scrollIntoView moves the page as well as the harmony row"
    assert_includes js, "if(box.left<view.left)el.scrollLeft-=view.left-box.left"
    assert_includes js, "else if(box.right>view.right)el.scrollLeft+=box.right-view.right"
  end

  def test_fugue_polyphony_covers_the_counterpoint
    assert_includes js, "fugue:new Tone.PolySynth({voice:Tone.Synth,maxPolyphony:16",
                    "four voices plus mordents need more than four slots"
  end

  def test_experimental_dsp_defaults_are_audible
    assert_includes js, "const LAB={labSpace:60,labMorph:55,labChaos:35,labGrain:60,labFreeze:45,labSpatial:60,labNotch:12,labAdaptive:15,labDenoise:40}"
    assert_includes js, "const CLUB_AUDIO={...CLUB_TEXTURE,...LAB,"
  end

  def test_trym_kit_tuning_and_voice_fx_are_shared_by_live_and_wav_paths
    assert_includes js, "pitch.kick"
    assert_includes js, "pitch.kickSub"
    assert_includes js, "pitch.kickBody"
    assert_includes js, "pitch.snareRing"
    assert_includes js, "kitProfile.kick.tone"
    assert_includes js, "kitProfile.snare.tone"
    assert_includes js, "legacyKeysInput.connect(keySat)"
    assert_includes js, "padsN.connect(padsFlt)"
    assert_includes js, "padsLFO.connect(padsFlt.frequency)"
    assert_includes js, "profile.rig.delay.feedback"
    assert_includes js, "profile.rig.delay.lowpass"
  end
  def test_trym_stereo_pan_and_vinyl_rig_apply_in_live_and_offline
    assert_includes js, "const panners=createTRYMPanners();"
    assert_includes js, "profile.rig.vinyl.level"
    assert_includes js, "profile.rig.vinyl.crackle"
    assert_includes js, "vinylFlt.connect(masterG)"
    assert_includes js, "crackleFlt.connect(masterG)"
    assert_includes js, "Math.max(.001,Number(level)||1);panner.pan.value"
  end
  def test_master_gain_stays_a_gain_and_audio_boot_does_not_block_on_fetch
    assert_includes js, "const masterG=new Tone.Gain(mix.master/100);"
    assert_includes js, "masterG.connect(tapeAlign);tapeAlign.connect(dryMaster);dryMaster.connect(mixSum);"
    assert_includes js, "flt.connect(tape);"
    assert_includes js, "tape.connect(comp);"
    assert_includes js, "comp.connect(widener);"
    assert_includes js, "widener.connect(limiter);limiter.connect(masterPath);"
    assert_includes js, "masterPath.connect(outputGate);"
    assert_includes js, "const monoBass=connectBassMono(ctx,outputGate,masteringInput);"
    assert_includes js, "if(masterG)smooth(masterG.gain,mix_.master/100);"
    assert_includes js, "if(tapeSat)smooth(tapeSat.wet,liveGraph?.analog?0:aud_.tape/100*.65);"
    assert_includes js, "if(liveGraph?.drumDrive)smooth(liveGraph.drumDrive.wet,aud_.drive/100*.75);"
    assert_includes js, "drumDrive.connect(legacyDrum);"
    assert_includes js, "trymAudioProfileLocked=true;"
    refute_includes js, "await trymAudioProfileReady"
  end


  def test_sub_bass_is_note_gated_not_a_permanent_oscillator
    builder = js[/function createToneInstruments\(patches=\{\}\)\{(.*?)\n\}/m, 1] or raise "no Tone.js instrument builder"
    trigger = js[/function triggerNotes\(.*?(?=\nfunction scheduleLoop)/m] or raise "no triggerNotes"
    assert_includes builder, "const bassSub=new Tone.Synth("
    refute_includes builder, "new Tone.Oscillator(t.bass.sub_frequency,t.bass.sub_oscillator).start()"
    assert_includes trigger, "synths.bassSub.triggerAttackRelease("
    refute_includes trigger, "synths.bassSub.frequency.setValueAtTime"
  end

  def test_all_instrument_families_are_scheduled_by_the_same_transport_callback
    scheduler = js[/function scheduleLoop\(time\)\{(.*?)(?=\nlet stepUiByIndex)/m, 1] or raise "no scheduleLoop"
    assert_includes scheduler, "playStep(st_.idx,scheduledTime"
    trigger = js[/function triggerNotes\(.*?(?=\nfunction scheduleLoop)/m] or raise "no triggerNotes"
    %w[synths.kick.triggerAttackRelease synths.bass.triggerAttackRelease synths.keys.triggerAttackRelease synths.pads.triggerAttackRelease].each do |voice|
      assert_includes trigger, voice
    end
  end

  def test_live_and_offline_hats_keep_profile_metal_tone_with_short_envelopes
    assert_includes js, %q{function createDrumBank(ctx,profile,connect,machine="tr808")}
    assert_includes js, "...createDrumRouter(Tone.getContext().rawContext,p,Tone.connect,patches.drumMachine"
    assert_includes js, "const metal=[1,1.483,1.932,2.546,2.63,3.897];"
    assert_includes js, "hat:[k.hat.decay,t.hat.attack,n.hat"
    assert_includes js, "open:[k.openhat.decay,t.openhat.attack,n.open"
    assert_includes js, "hatFlt=new Tone.Filter(5500,'highpass')"
    assert_includes js, "openFlt=new Tone.Filter(4200,'highpass')"
    assert_includes js, "hatN.connect(hatFlt)"
    assert_includes js, "openN.connect(openFlt)"
    assert_includes js, "hitGate(Math.min(sixteenthDuration*.5,.06))"
  end

  def test_console_bridge_and_audio_probe
    assert_includes html, '<script id="console-bridge">'
    assert_operator html.index('<script id="console-bridge">'), :<, html.index('<script id="tone-vendor">')
    assert_includes js, "window.trymConsoleSink=mirrorConsole;"
    assert_includes html, 'id="copy-log"'
    assert_includes html, 'id="audio-test"'
    assert_includes js, "gain.connect(ctx.destination);"
    assert_includes js, "logAudioState();"
  end

  def test_percussion_uses_independent_one_shots_and_permanent_dry_routes
    assert_includes js, "const source=ctx.createBufferSource()"
    assert_includes js, "source.start(at);source.stop(end);"
    assert_includes js, "drumClean.connect(legacyDrum);legacyDrum.connect(drumG);"
    assert_includes js, "legacyDrumOut.connect(drumFXSend);"
    assert_includes js, "drum:[drumFXSend,masterG,revSend,dlySend]"
    assert_includes js, "bass:[bassFXSend,masterG,revSend,dlySend]"
    assert_includes js, "legacyBassOut.connect(bassFXSend);"
    assert_includes js, 'id="reset-mix"'
    refute_includes js, "oneShotMetal("
  end

  def test_closed_hat_gate_finishes_before_the_next_humanized_sixteenth
    assert_includes js, "hitGate(Math.min(sixteenthDuration*.5,.06))"
    assert_includes js, "ratchetSpan/ratch*.9"
    assert_includes js, "const relative=swing(lane,stepIdx);"
    assert_includes js, "return Math.max(0,baseTime+softQuantizeSeconds(relative,sixteenth,q)+microtimingSeconds(offset(lane),sixteenth));"
  end

  def test_closed_hat_microtiming_breathes_on_both_sides_of_the_grid
    values = js[/const groove=\{.*?h:\[([^\]]+)\]/m, 1]&.split(",")&.map { Integer(_1) }
    refute_nil values, "the live groove must expose its closed-hat offsets"
    assert_equal 16, values.size
    assert values.any?(&:negative?), "some closed hats must lead the grid"
    assert values.any?(&:positive?), "some closed hats must trail the grid"
    assert_operator values.uniq.size, :>=, 8, "microtiming must describe a phrase, not one repeated nudge"
    assert_operator values.map(&:abs).max, :<=, 25, "the browser clamp's 25ms ceiling is an upper bound"
  end

  def test_master_path_avoids_the_old_serial_overprocessing_chain
    init = js[/async function initAudio\(.*?(?=\nfunction applyFX)/m] or raise "no initAudio"
    apply = js[/function applyFX\(\)(.*?)\n\}/m, 1] or raise "no applyFX"
    refute_includes init, "new Tone.Phaser("
    refute_includes init, "new Tone.WaveShaper("
    refute_includes init, "vintageSat=new Tone.Chebyshev(2)"
    refute_includes init, "new Tone.Compressor(-24,3)"
    refute_includes init, "new Tone.Noise('pink').start()"
    assert_includes init, "widener.connect(limiter);"
    assert_includes apply, "PARAMS.COMP_RATIO_MAX"
  end

  def test_trym_front_panel_has_a_numbered_step_ruler
    assert_includes html, 'class="machine_header"'
    assert_includes html, 'class="studio_module"'
    assert_includes css, '.machine_header'
    assert_includes css, '.track-ruler'
    assert_includes js, "ruler.className='track-ruler'"
    assert_includes js, "tick.textContent=String(i+1).padStart(2,'0')"
  end

  def test_offline_export_clamps_negative_first_step_humanization
    assert_includes js, "const at=Math.max(0,time+swingOffsetSeconds(index,opts.sixteenth||60/aud.bpm/4,aud.swing*(aud.pocket??68)/100,true));"
    assert_includes js, "const t=noteTime(v);"
    assert_includes js, "noteTime(\"b\")"
    assert_includes js, "noteTime(\"keys\")"
    assert_includes js, "noteTime(\"p\")"
  end

  def test_wav_export_encodes_native_audio_buffer_as_pcm16
    encoder = js[/function encodeWav16\(audioBuffer\)\{(.*?)\n\}/m, 1] or raise "no PCM WAV encoder"
    assert_includes encoder, "writeText(0,'RIFF');"
    assert_includes encoder, "writeText(8,'WAVE');"
    assert_includes encoder, "view.setUint16(20,1,true);"
    assert_includes encoder, "view.setUint16(34,bytesPerSample*8,true);"
    assert_includes encoder, "audioBuffer.getChannelData(channel)"
    assert_includes encoder, "view.setInt16(offset,sample<0?sample*32768:sample*32767,true);"
    assert_includes js, "wav=encodeWav16(rendered);"
    refute_includes js, "Tone.Buffer.toWav"
  end

  def test_visual_step_cursor_waits_for_the_first_transport_tick
    assert_includes js, "const next=st_.visualIdx>=0&&Math.floor(st_.visualIdx/16)===st_.bank?st_.visualIdx%16:-1;"
    assert_includes js, "if(next>=0&&next<stepUiByIndex.length)stepUiByIndex[next].forEach(el=>el.classList.add('playing'));"
  end

  def test_sequencer_grid_renders_the_current_pattern_on_boot_and_selection
    refresh = js[/function refreshStepGrid\(\)(.*?)\n\}/m, 1] or raise "no state-driven step renderer"
    sync = js[/function syncUIFromState\(\)(.*?)\n\}/m, 1] or raise "no syncUIFromState"
    build = js[/function buildUI\(\)(.*?)(?=\nfunction showCtxMenu\()/m, 1] or raise "no buildUI"

    assert_includes refresh, "const pattern=DRUM_PATTERNS[pat_.d]||{};"
    assert_includes refresh, "step.setAttribute('aria-pressed',velocity>0?'true':'false');"
    assert_includes refresh, "step.dataset.prob"
    assert_includes sync, "refreshStepGrid();"
    assert_includes build, "const updateVelFill=refreshStepGrid;"
    assert_includes build, "refreshStepGrid();updateRootDisplay();highlightActiveChip();"
  end

  def test_transport_and_controls_have_real_hit_areas_and_explicit_states
    assert_includes html, 'class="machine_header"'
    assert_includes html, 'class="studio_module"'
    assert_includes html, 'class="transport transport_primary"'
    assert_includes html, 'class="transport_actions"'
    assert_includes html, 'aria-pressed="false" title="Play or pause (Space)"'
    assert_includes js, "$id('play').setAttribute('aria-pressed','true');"
    assert_includes js, "$id('play').setAttribute('aria-pressed','false');"
    assert_includes css, "input[type=range]{width:100%;height:30px;"
    assert_includes css, "accent-color:var(--acc)"
    assert_includes css, "#play{min-width:104px;min-height:44px}"
    assert_includes css, ".step{min-height:44px}"
  end

  def test_layout_control_uses_two_predictable_density_modes
    assert_includes js, 'const DENSITIES=Object.freeze(["comfortable","compact"]);'
    assert_includes js, "st_.density=st_.density==='comfortable'?'compact':'comfortable';"
    refute_includes js, "Array.from({length:50}"
  end
  private

  def range_value(name)
    match = html.match(/id="#{Regexp.escape(name)}"\s+type="range"[^>]*\bvalue="([\d.]+)"/)
    raise "dilla.html has no range ##{name}" unless match

    match[1].to_f
  end

  def style_names = js.scan(/\{n:'([^']+)'/).flatten

  # The F-minor Dub row is the engine-original boot anchor; other tests read
  # their tables directly. Key defaults to bluehour's four-on-the-floor grid.
  def boot_drum(key = "bluehour")
    grid = mirror.fetch("techno").find { |piece| piece.dig("browser", "d") == key }
    return %w[k s c h o].to_h { |lane| [lane, Array.new(16, 0).tap { |row| Array(grid.dig("drums", lane)).each { |step, level| row[step] = level } }] } if grid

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
  JS = File.join(ROOT, "dilla", "dilla.html")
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

  # TRYM opens inside Brgen Radio, so it wears Brgen's values, read from Brgen's own file.
  def test_palette_is_brgens_and_install_metadata_agrees
    tokens = File.read(File.expand_path("../../../RAILS/__shared/app/assets/stylesheets/_dialect_tokens.scss", __dir__))
    accent = tokens[/@mixin brgen-old-dark-tokens \{.*?--accent: (#\h+)/m, 1]
    shell = css[/Brgen's shell.*\z/m]
    assert_includes shell, "--acc:#{accent}"
    assert_includes shell, "--bg:#000"
    assert_includes shell, "max-width:632px"
    assert_includes html, '<meta name="theme-color" content="#000000">'
    manifest = JSON.parse(File.read(File.join(File.dirname(HTML), "manifest.webmanifest")))
    assert_equal "#000000", manifest.fetch("theme_color")
    assert_equal "#000000", manifest.fetch("background_color")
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

class TestSharedDillaCuts < Minitest::Test
  def setup
    require_relative "../dilla"
  end

  def test_pressure_print_and_slum_village_share_the_source
    pressure = Dilla.progression_by_ref("pressure-print")
    assert_equal [128, 64], pressure.values_at("bpm", "bars")
    assert_equal 1, pressure.fetch("keys").first.first
    assert_equal 2, pressure.fetch("bass").first.first
    glow = Dilla.progression_by_ref("archive-slum_village")
    assert_equal [98, 48], glow.values_at("bpm", "bars")
    assert_equal %w[G3 B3 D4 F#4 B4], glow.fetch("segments").first.fetch("keys")
    assert_equal [[0, 0.9], [6, 0.7], [12, 0.85]], glow.fetch("drum_grid").fetch("kick")
  end

  def test_first_four_slum_village_bars_have_no_pad_or_bass
    opts = Dilla.parse_cli(%w[--progression archive-slum_village --bars 4 --seed 42])
    rng = Dilla::Rng.new(42)
    plan, performer, groove, _kit, _voice, rig, drums = Dilla.resolve_cast(opts, showcase: nil, rng:)
    events = Dilla.sequence_events(opts, plan, groove, drums, rig, performer, rng)
    assert_empty events.fetch(:bass)
    assert events.fetch(:chord).any?
    refute events.fetch(:chord).any? { |event| event.meta["voice"] }
  end
end
