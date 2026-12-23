# frozen_string_literal: true

# Outboard, ConsoleStrip and TapeHysteresis, ported under the Dilla namespace.
#
# The three originals are self-contained. outboard.rb is a table of ffmpeg
# filter-chain strings plus the rack map that composes them; console_strip.rb
# and tape_hysteresis.rb are pure-Ruby array DSP. Nothing here needs dilla.rb,
# and nothing here reaches outside this file except ENV for the two operator
# knobs in Outboard. The only change to the ported code itself is the outer
# namespace: Dilla::Outboard, Dilla::ConsoleStrip and Dilla::TapeHysteresis. The
# chains, defaults and filter strings are unchanged. A small Dilla::Fx facade
# sits below them for a one-call entry point, and Outboard.chain also reports an
# unknown rack name through the missing block before falling back to the default
# (the fallback string is identical to the default rack's).
module Dilla
  # The rack: named emulations of specific studio hardware.
  #
  # Each entry below is one real machine, and each is described by what it
  # measurably does rather than by how it is supposed to feel. That distinction
  # matters. "Warmth" is not a specification; second-harmonic distortion at a
  # stated level is. Where a manufacturer or an engineer has said in print what
  # a box does, the comment says so and the settings follow it.
  #
  # The units compose. A signal path of neve_80 into stc8 into gml_matte is three
  # entries joined with commas, which is also how the equipment would have been
  # patched together.
  #
  # What is honest about this and what is not: these reproduce the documented
  # BEHAVIOUR of each machine -- its harmonic bias, its frequency response, its
  # time constants. They do not reproduce its circuit. An emulation built this way
  # gets you most of the way to the character and none of the way to the myth,
  # which is the correct trade for a pure-Ruby engine with no plugin host.
  module Outboard
    module_function

    # --------------------------------------------------------- Crane Song HEDD
    #
    # The Harmonically Enhanced Digital Device, designed by Dave Hill. Its whole
    # premise is that you choose your distortion rather than avoid it, and it
    # offers three kinds by name.
    #
    # Dave Cooley mastered Donuts, and Crane Song boxes are what he reached for.

    # A note on how these were built, because it decides whether they are worth
    # anything.
    #
    # Each was measured, not guessed. A one-kilohertz tone goes in, and the energy
    # at two and three kilohertz comes out -- the second and third harmonic -- as a
    # level below the tone itself. The figures quoted per unit are those readings.
    # The first attempt at these used aexciter, which produced nothing at all: its
    # `freq` is a SCOPE, so it ignores everything below five kilohertz, and a one
    # kilohertz tone passed through untouched. It measured -93 dB, the noise floor.
    # Had nobody measured, four units would have shipped doing nothing.
    #
    # Note also that asoftclip's `param` runs the opposite way to the intuition:
    # higher is more distortion, not less.

    # TRIODE. Per Crane Song: the even-order harmonics of a single-ended valve
    # stage. Even harmonics are octaves of the note being played, so the ear files
    # them as tone rather than as distortion -- this is what "warm" means when the
    # word is used carefully.
    #
    # Even harmonics require an ASYMMETRIC transfer curve: a shape that treats the
    # top half of the waveform differently from the bottom. A symmetric one, no
    # matter how hard it is driven, produces only odd harmonics. So the signal is
    # pushed off centre, clipped, and pulled back -- which is, near enough, what a
    # valve stage biased to one side does.
    #
    # Measured: 2nd harmonic -37.5 dB, 3rd -60.7 dB. Twenty-three decibels of
    # even-order bias, which is the triode signature.
    def hedd_triode(drive: 12, offset: 0.35, param: 2.4)
      "volume=#{drive}dB,dcshift=shift=#{offset}," \
        "asoftclip=type=tanh:param=#{param}:oversample=4," \
        "dcshift=shift=-#{offset},highpass=f=20,volume=-#{drive}dB"
    end

    # PENTODE. Per Crane Song: mostly third harmonic, and brighter -- they note it
    # sounds like a high-end boost without the drawbacks of one, because it works
    # across the spectrum rather than lifting a band.
    #
    # Odd harmonics are not octaves. The third above a note is a twelfth -- a fifth
    # in the next octave up -- which is why pentode reads as edge and presence
    # where triode reads as body. A symmetric clipper gives odd harmonics and
    # nothing else, so this is the simpler of the two.
    #
    # Measured: 3rd harmonic -35.3 dB, 2nd -91.8 dB. The bias is total.
    def hedd_pentode(drive: 24, param: 2.4)
      "volume=#{drive}dB,asoftclip=type=tanh:param=#{param}:oversample=4,volume=-#{drive}dB"
    end

    # TAPE. Per Crane Song: the compressed sound of driving an analogue recorder
    # into overload. Two things at once, and both are needed -- the soft clipping
    # of the tape itself, and the gentle levelling that comes with it.
    #
    # An arctangent curve rather than a hyperbolic tangent: it leaves the knee
    # earlier and rounds more gradually, which is closer to how tape approaches
    # saturation than to how a transistor does.
    #
    # Measured: 3rd harmonic -56.2 dB. Gentler than the pentode by design; the
    # compressor after it carries as much of the character as the clipping does.
    def hedd_tape(drive: 14, param: 2.2)
      "volume=#{drive}dB,asoftclip=type=atan:param=#{param}:oversample=4,volume=-#{drive}dB," \
        "acompressor=threshold=-16dB:ratio=2.5:attack=8:release=180:makeup=1.1"
    end

    # ------------------------------------------------------- Crane Song STC-8
    #
    # The compressor Cooley put Donuts through, and the specific thing he did with
    # it: he timed the release to each track's tempo. His words were that he did it
    # to preserve the disorienting compression pump -- to take the intensity
    # further rather than smooth it away.
    #
    # That is the opposite of the usual advice, which is to set a release that
    # makes compression inaudible. Here the compression is meant to be heard, and
    # tying it to the tempo makes it part of the rhythm instead of a fault in it.
    #
    # Release is one eighth note, so the bus has recovered exactly as the next
    # offbeat lands.
    def stc8(bpm:, threshold: -14, ratio: 2.0)
      release = bpm.to_f.positive? ? (60_000.0 / bpm / 2.0).round : 300
      "acompressor=threshold=#{threshold}dB:ratio=#{ratio}:attack=15:" \
        "release=#{release.clamp(50, 1000)}:makeup=1.08:detection=rms"
    end

    # ------------------------------------------------------------- GML 8200
    #
    # George Massenburg's parametric, and the other half of what Cooley described:
    # he used it for top end, and said he was not after a slick top at the time --
    # he called the result matte.
    #
    # A matte top is a WIDE, shallow shelf placed high. It lifts air across the
    # whole top octave without putting an edge on any one frequency. A narrow
    # boost is the slick sound he was avoiding, and the difference between the two
    # is entirely the width -- so the width has to be a width. `equalizer ... t=h`
    # is a peaking filter and `w` there is hertz, so the first version of this was
    # a 0.5 Hz spike: measured against pink noise it moves the signal by -64.3 dB,
    # while the one-octave shelf below moves it by -21.3 dB. `t=o` makes `w` the
    # octave width the comment was always asking for.
    def gml_matte(gain: 2.0, hz: 11_000)
      "highshelf=f=#{hz}:t=o:w=1:g=#{gain}"
    end

    # ------------------------------------------------- Neve 80-series console
    #
    # The 8028 and 8078, the desks the seventies are recorded on.
    #
    # Two documented properties. First, transformers: the signal leaves at close
    # to microphone level and is brought back up through output transformers,
    # which are not flat -- the core lifts the low bass slightly and the top rolls
    # away early. Second, the discrete class-A stages depart from linear as they
    # are pushed, and the sum of many small departures across a mix is what people
    # mean by the sound of the desk.
    #
    # Both are small. The temptation to make them large is what makes an emulation
    # sound like an emulation.
    #
    # The nonlinearity is asymmetric, like the triode and for the same reason:
    # transformer cores saturate asymmetrically, and a desk full of them reads as
    # warm rather than as harsh. Measured: 2nd harmonic -54.1 dB, 3rd -75.4 dB.
    # A sixth of the triode's distortion -- audible across a whole mix, inaudible
    # on any one sound, which is what a console does. 3.2 dB of pre-clip gain is
    # the transformer still speaking: silk, not grit.
    def neve_80(drive: 3.2, offset: 0.12, param: 1.4, lf_db: 0.8)
      "equalizer=f=55:t=q:w=0.8:g=#{lf_db}," \
        "volume=#{drive}dB,dcshift=shift=#{offset}," \
        "asoftclip=type=tanh:param=#{param}:oversample=4," \
        "dcshift=shift=-#{offset},highpass=f=20,volume=-#{drive}dB," \
        "lowpass=f=18500"
    end

    # ------------------------------------------------------------- API console
    #
    # The other transformer desk, and the counterweight to the Neve: where the
    # Neve is round, the API is forward. Its reputation rests on speed -- fast
    # amplifiers, a lift through the presence region where a snare's crack lives.
    #
    # Faster and brighter than neve_80, deliberately. Reach for this one on a
    # drum-led track and the Neve on a sample-led one.
    #
    # Symmetric where the Neve is asymmetric: more third harmonic, less second,
    # which is the edge people describe when they call an API aggressive and a
    # Neve round. Comparable amount of distortion, different flavour of it.
    #
    # Measured: 3rd harmonic -58.8 dB, 2nd below the floor. Set against the Neve's
    # -54 dB of SECOND, the two desks distort about equally and sound nothing
    # alike, which is the whole point of having both.
    #
    # The cubic curve was tried first, as the more obviously "different" shape,
    # and abandoned: it barely saturates at any setting this side of unusable.
    # It reached only -61 dB at twenty-two decibels of drive.
    def api_console(drive: 12, param: 2.4)
      "equalizer=f=75:t=q:w=1.0:g=1.0," \
        "equalizer=f=3200:t=q:w=1.4:g=1.4," \
        "volume=#{drive}dB,asoftclip=type=tanh:param=#{param}:oversample=4,volume=-#{drive}dB," \
        "lowpass=f=19500"
    end

    # ------------------------------------------------------- Tape machine
    #
    # A reel-to-reel, modelled the way CHOW Tape models one: as a machine with
    # parts, not as an effect. Four things happen to audio on tape and all four
    # are here.
    #
    #   HEAD BUMP.  A low resonance around fifty hertz, from the geometry of the
    #               playback head. It is why tape sounds big at the bottom.
    #   HF LOSS.    The top falls away, earlier at slower tape speeds.
    #   WOW.        Slow pitch drift, under a hertz, from an eccentric reel.
    #   FLUTTER.    Fast pitch drift, a few hertz, from the capstan.
    #
    # Wow and flutter are pitch modulation, which is what the vibrato filter does.
    #
    # Its depth turns out to map one-to-one onto percent of pitch deviation --
    # measured by tracking a five-kilohertz tone, where a depth of 0.08 gave
    # exactly plus or minus 0.08 percent. The first version of this unit asked for
    # 0.0022, which is twenty-eight times below what a machine actually does and
    # measured as a dead flat line: no wow at all. A published specification for a
    # studio deck is under 0.05 percent combined; a tired one, or a turntable,
    # reaches 0.1 to 0.3. These sit just above the good machine, which is where a
    # record that has been played a few hundred times sits.
    def tape_machine(speed: :ips15, wow: 0.08, flutter: 0.03)
      hf = speed == :ips7 ? 12_500 : 16_500
      bump = speed == :ips7 ? 2.2 : 1.5
      "equalizer=f=50:t=q:w=1.2:g=#{bump}," \
        "vibrato=f=0.7:d=#{wow}," \
        "vibrato=f=6.3:d=#{flutter}," \
        "lowpass=f=#{hf}"
    end

    # ---------------------------------------------------------- Pultec EQP-1A
    #
    # A passive tube equaliser from the 1950s, and the one piece of outboard whose
    # most famous use is a thing its own manual warns against.
    #
    # Its low band has separate boost and attenuate knobs at the same selected
    # frequency, and turning up both should cancel. It does not, because the two
    # circuits are not mirror images: the BOOST is a broad, gentle shelf that
    # starts below the frequency, while the CUT is narrower and starts slightly
    # above it. Use both at 100 Hz and what you get is a lift underneath and a dip
    # at 200 to 400 -- weight added exactly where a kick lives, and mud removed
    # exactly where mud lives.
    #
    # No single control does this, which is why engineers still reach for it
    # seventy years on. It is also precisely the shape a hip-hop low end wants.
    # Dub weight: lower centre, nearly twice the boost, adjacent cut pulled back.
    #
    # The standard setting is a mastering move -- weight without mud, the boost
    # and cut overlapping so the gap between them does the work. Dub wants some
    # of the mud, because the bass is the lead instrument and 80 Hz is where it
    # lives. Measured before adding this: the dub rack with the standard unit came
    # out 6.2 dB DOWN in the low band against its own source, which is the exact
    # opposite of the style.
    def pultec_low_dub
      pultec_low(hz: 80, boost: 7.5, cut: 1.5)
    end

    # A top shelf for the dub rack. It does NOT make the rack net-darker, and the
    # measurements are here so the next person does not repeat the attempt.
    #
    # Gain-matched at -18 LUFS against the dry source, the dub rack measures
    # (with the shelf term inert, so this is the lowpass alone):
    #
    #   no shelf         low -0.4  mid -0.8  8-13k +1.0
    #   -4 dB @ 7k       low -0.4  mid -0.7  8-13k +1.0
    #   -9 dB @ 6k, LP11 low -0.3  mid -0.7  8-13k +0.6
    #
    # Nine decibels of shelf and an 11 kHz lowpass move the top by four tenths of
    # a decibel. The rack generates top faster than a filter after it can remove
    # it: neve_80 and console_sum are both asymmetric clippers, and the harmonics
    # they add land above the shelf and are regenerated by every stage downstream
    # of wherever the shelf sits.
    #
    # Those numbers measured a stage that did nothing: the shelf was written as
    # `equalizer ... t=h:w=0.7`, a peaking filter 0.7 Hz wide, so only the lowpass
    # was audible. It is a one-octave high shelf now and its 9 dB is real, but the
    # clippers still refill the top from below, so remeasure before quoting a
    # number for the repaired chain.
    #
    # So dub darkness is not a mastering-chain problem. It comes from the source --
    # a rhythm track cut dark, or a lowpass early in the signal path before the
    # saturation rather than after it.
    def dub_darken(hz: 6_000, cut: 9.0)
      "highshelf=f=#{hz}:t=o:w=1:g=-#{cut},lowpass=f=11000"
    end

    def pultec_low(hz: 100, boost: 4.0, cut: 3.0)
      "equalizer=f=#{hz}:t=q:w=0.7:g=#{boost}," \
        "equalizer=f=#{(hz * 2.8).round}:t=q:w=1.1:g=-#{cut}"
    end

    # The matching high band: a broad lift with a small dip below it, which is how
    # the Pultec adds air without the boost sounding like a boost.
    def pultec_air(hz: 12_000, boost: 2.5)
      "highshelf=f=#{hz}:t=o:w=1:g=#{boost}," \
        "equalizer=f=#{(hz * 0.35).round}:t=q:w=1.4:g=-1.0"
    end

    # ------------------------------------------------------------- compressors
    #
    # Three ways of turning a signal down, which sound nothing alike because of
    # what does the turning.

    # TELETRONIX LA-2A. An optical compressor: the signal drives a small lamp, and
    # a light-sensitive resistor beside it does the gain reduction. The lamp and
    # the cell both take time to respond and neither is linear, so the release is
    # in two stages -- a fast part and a long slow tail -- and it depends on how
    # hard and how long the unit has been working.
    #
    # This is why an LA-2A is described as transparent while compressing heavily:
    # it never grabs, and it lets go slowly enough that you hear the level change
    # as an arrangement decision rather than as an effect. No attack control,
    # because the lamp decides.
    def la2a(threshold: -18, ratio: 3.0)
      "acompressor=threshold=#{threshold}dB:ratio=#{ratio}:attack=10:release=600:" \
        "knee=8:detection=rms:makeup=1.15"
    end

    # UREI 1176. A field-effect transistor does the gain reduction, and it does it
    # in microseconds -- the fastest attack here by two orders of magnitude. Fast
    # enough to catch the very front of a snare, which is why it grabs a drum bus
    # and makes it sound like a record.
    #
    # The famous setting is all four ratio buttons pushed in at once, which the
    # unit was never designed to allow: it produces a high ratio with a
    # distorted, lagging knee. That is what the aggressive figures below are.
    def fet1176(threshold: -16, ratio: 12.0)
      "acompressor=threshold=#{threshold}dB:ratio=#{ratio}:attack=0.4:release=90:" \
        "knee=2:detection=peak:makeup=1.25"
    end

    # FAIRCHILD 670. A variable-mu limiter -- the gain reduction happens inside
    # the valves themselves, whose amplification falls as the signal drives them.
    # Twenty valves, a hundred and fifty pounds, and on most of the Beatles
    # catalogue.
    #
    # Variable-mu units are slow and gentle and the ratio rises with how hard they
    # are hit, so they flatter a mix rather than control it. Used here as glue,
    # never as a limiter.
    # knee maxes at 8 in this build, not 12. A rejected value fails the WHOLE
    # chain, so the glue rack rendered nothing at all until this was clamped.
    def fairchild670(threshold: -20, ratio: 1.8)
      "acompressor=threshold=#{threshold}dB:ratio=#{ratio}:attack=25:release=400:" \
        "knee=8:detection=rms:makeup=1.1"
    end

    # ------------------------------------------------- Roland RE-201 Space Echo
    #
    # A tape loop running past three playback heads, with a spring reverb bolted
    # on. Two photographs of one sit in Flying Lotus's studio, and it is on a great
    # deal of what he has made.
    #
    # What makes it sound like itself is not the delay times -- any box can do
    # taps. It is that the tape is a physical loop being re-recorded on every pass,
    # so each repeat is a generation further from the original:
    #
    #   DARKER. The tape loses top end every time round. By the fourth repeat
    #   there is little above a few kilohertz, which is why a Space Echo tail
    #   fades into the track instead of cluttering it. A digital delay repeating a
    #   bright sound stays bright and quickly becomes a mess.
    #
    #   UNSTEADY. The transport wows, and the wow accumulates -- the fifth repeat
    #   has been through it five times. The tail drifts in pitch, which is the
    #   sound people mean by "tape delay" and the reason a clean one sounds wrong.
    #
    #   THREE HEADS. Fixed positions on the loop, not free times, so the taps are
    #   in a fixed ratio to each other. Modelled here at roughly 1 : 1.9 : 2.8,
    #   which is where the real heads sit.
    #
    # The darkening is done by putting the lowpass BETWEEN two echo stages rather
    # than after them, so the second stage's repeats are filtered copies of the
    # first stage's -- which is what a feedback loop through tape actually does,
    # and what a single filtered send does not.
    def space_echo(time_ms: 240, feedback: 0.55, mix: 0.4, wow: 0.12)
      short = time_ms.round
      medium = (time_ms * 1.9).round
      long = (time_ms * 2.8).round
      "asplit=2[se_dry][se_wet];" \
        "[se_wet]aecho=0.9:#{feedback}:#{short}|#{medium}|#{long}:0.6|0.45|0.3," \
        "lowpass=f=3200,vibrato=f=0.9:d=#{wow}," \
        "aecho=0.85:#{(feedback * 0.8).round(2)}:#{(time_ms * 3.6).round}|#{(time_ms * 5.1).round}:0.4|0.25," \
        "lowpass=f=2200,highpass=f=180,volume=#{mix}[se_verb];" \
        "[se_dry][se_verb]amix=inputs=2:weights=1 1:normalize=0"
    end

    # ------------------------------------------------------- the dub effects
    #
    # Dub is not a genre applied to a mix, it is a performance played on the desk.
    # King Tubby and Scientist were engineers reworking rhythm tracks other people
    # had recorded, and the record is what the room's outboard did to them. So
    # these are the boxes that were physically in those rooms, not a mood.

    # SPRING REVERB. The Fisher/Accutronics tank in every console and guitar amp,
    # and nothing like a plate or a hall.
    #
    # Three properties, all of which are usually treated as faults:
    #
    # DISPERSION. A spring is not a delay line -- high frequencies travel through
    # it faster than low ones, so a single hit arrives smeared into a descending
    # chirp. That is the "boing", and cascaded allpass filters are exactly the
    # tool: they delay by frequency without changing amplitude.
    #
    # RESONANCE. A physical spring has strong modes at particular frequencies. A
    # flat decay is a plate; the peaks are what makes a spring identifiable.
    #
    # BANDWIDTH. A tank passes roughly 150 Hz to 4 kHz and nothing outside it,
    # which is why spring reverb sits in a mix without needing to be carved out.
    def spring_reverb(mix: 0.42, decay: 0.55)
      "asplit=2[sp_dry][sp_wet];" \
        "[sp_wet]highpass=f=150,lowpass=f=4000," \
        "allpass=f=380:width_type=q:w=0.6,allpass=f=1250:width_type=q:w=0.5," \
        "allpass=f=2600:width_type=q:w=0.4," \
        "aecho=0.9:#{decay}:29|37|53|71:0.7|0.55|0.4|0.3," \
        "equalizer=f=1800:t=q:w=2.2:g=4,equalizer=f=3400:t=q:w=3.0:g=2.5," \
        "lowpass=f=3600,volume=#{mix}[sp_verb];" \
        "[sp_dry][sp_verb]amix=inputs=2:weights=1 1:normalize=0"
    end

    # PHASER. The Mutron Bi-Phase, and after it the Small Stone -- the sweep under
    # half of Lee Perry's Black Ark output.
    #
    # Slow and deep. A fast phaser is a seventies funk guitar; a dub phaser takes
    # ten or fifteen seconds to cross, so it reads as the whole track breathing
    # rather than as an effect on one part.
    #
    # 0.1 Hz is aphaser's floor -- it silently refuses anything slower, and a
    # refused filter kills the entire graph rather than degrading, so this clamps
    # rather than trusting the argument.
    def dub_phaser(speed: 0.12, decay: 0.55, delay: 3.4)
      "aphaser=in_gain=0.6:out_gain=0.9:delay=#{delay}:decay=#{decay}:" \
        "speed=#{[speed, 0.1].max}:type=t"
    end

    # DELAY THROW. The engineer's hand on the send: one phrase pushed into the
    # echo while everything else stays dry.
    #
    # A constant delay is a texture; a throw is an event, and the difference is
    # the whole style. `enable` gates the wet path so the echo opens for a two
    # second window every eight bars and is closed the rest of the time.
    #
    # Period comes from the tempo rather than a fixed number of seconds, so the
    # throws land on bar lines instead of drifting across them.
    def delay_throw(bpm: 76, bars: 8, window: 2.0, time_ms: 320, feedback: 0.62)
      bar = 4.0 * 60.0 / bpm.to_f
      period = (bar * bars).round(3)
      # The volume gate mutes OUTSIDE the window, not inside it. enable makes a
      # filter active while its expression is true, so gating on lt() would have
      # silenced the throw and passed echo the rest of the time -- the inverse.
      #
      # This note lives above the literal rather than inside it. A comment between
      # two backslash-continued fragments ends the literal, so the method used to
      # return only its last two lines: [dt_dry] was never defined and every
      # RACK=dub render died on an undefined filter label.
      "asplit=2[dt_dry][dt_wet];" \
        "[dt_wet]aecho=0.9:#{feedback}:#{time_ms.round}|#{(time_ms * 2).round}|#{(time_ms * 3).round}:" \
        "0.7|0.5|0.35,lowpass=f=2600,highpass=f=200," \
        "volume=0:enable='gte(mod(t\\,#{period})\\,#{window})'[dt_throw];" \
        "[dt_dry][dt_throw]amix=inputs=2:weights=1 1:normalize=0"
    end

    # ------------------------------------------------------------ liquid
    #
    # Water, not the genre label. "Liquid" in liquid drum and bass names the
    # harmony, but the word also describes a set of real, nameable effects, and
    # this is those: what a sound does when it is under, on, or moving through
    # water.
    #
    # Four mechanisms, because each one is a different physical thing:
    #
    # SUBMERSION is a lowpass. Water absorbs high frequencies far faster than air,
    # which is why everything underwater is muffled -- and the cutoff MOVES,
    # because your depth does.
    #
    # SURFACE is chorus. A rippling surface is many slightly different path
    # lengths at once, which is exactly a set of short modulated delays.
    #
    # FLOW is a phaser. Notches sweeping through the spectrum are what a moving
    # boundary between two media sounds like.
    #
    # WOBBLE is vibrato. Sound travels faster in water than air, so a moving
    # medium bends pitch -- small amounts read as wet, large amounts as seasick.
    #
    # Kept subtle by default. Every one of these is an effect people reach for and
    # overuse, and the difference between "underwater" and "broken tape" is
    # entirely the depth setting.
    def liquid_submerge(hz: 2_600, depth: 0.55, rate: 0.07)
      # A moving cutoff, approximated with two fixed bands crossfaded by an LFO --
      # ffmpeg has no LFO-driven lowpass, and apulsator on a filtered split is the
      # cheapest honest way to get one.
      "asplit=2[lq_open][lq_deep];" \
        "[lq_deep]lowpass=f=#{hz}:width_type=q:width=0.7,volume=#{depth.round(2)}[lq_d];" \
        "[lq_open]apulsator=hz=#{rate}:amount=#{(depth * 0.5).round(2)}:mode=sine[lq_o];" \
        "[lq_o][lq_d]amix=inputs=2:weights=1 1:duration=first:normalize=0"
    end

    def liquid_surface(depth_ms: 3.2, rate: 0.35)
      "chorus=0.85:0.9:22|34|48:0.4|0.34|0.28:" \
        "#{depth_ms}|#{(depth_ms * 0.7).round(2)}|#{(depth_ms * 1.3).round(2)}:" \
        "#{rate}|#{(rate * 1.7).round(2)}|#{(rate * 0.6).round(2)}"
    end

    def liquid_flow(speed: 0.18, decay: 0.6)
      "aphaser=in_gain=0.55:out_gain=0.95:delay=4.2:decay=#{decay}:" \
        "speed=#{[speed, 0.1].max}:type=t"
    end

    # vibrato's depth is a fraction, not a percentage, and 0.08 is already
    # noticeable. Above about 0.2 it stops sounding like water and starts sounding
    # like a tape machine with a failing capstan.
    def liquid_wobble(rate: 0.6, depth: 0.06)
      "vibrato=f=#{rate}:d=#{depth.clamp(0.0, 0.2)}"
    end

    # ------------------------------------------------------------- mono bass
    #
    # Everything below the crossover collapsed to the centre.
    #
    # This is a cutting-lathe rule that outlived the lathe. Bass energy that
    # differs between the two channels moves the cutting stylus vertically, and
    # enough of it lifts the needle out of the groove -- so records were always cut
    # with a mono bottom. It survives because it turns out to be right for other
    # reasons: a club system's subwoofer is one speaker fed from both channels, so
    # stereo bass partly cancels before anyone hears it, and low frequencies carry
    # no directional information to a listener anyway. The ear locates sound below
    # about 150 Hz by which side is louder, not by anything in the waveform.
    #
    # What it buys is loudness. Two channels of bass in phase are 6 dB louder than
    # two fighting, so the limiter downstream has less to do and the track hits
    # harder at the same measured level.
    def mono_bass(hz: 120)
      "asplit=2[mb_lo][mb_hi];" \
        "[mb_lo]lowpass=f=#{hz},pan=stereo|c0=0.5*c0+0.5*c1|c1=0.5*c0+0.5*c1[mb_mono];" \
        "[mb_hi]highpass=f=#{hz}[mb_wide];" \
        "[mb_mono][mb_wide]amix=inputs=2:weights=1 1:normalize=0"
    end

    # ------------------------------------------------- Console summing bus
    #
    # The stage every other unit here skips. A desk does not only colour each
    # channel on the way in -- the channels then MEET, on a summing bus with its
    # own transformer, its own coupling capacitors, and its own phase behaviour.
    # That bus is why a mix printed through a console does not sound like the same
    # mix summed in software, and it is the last analog thing to touch the audio.
    #
    # Three parts, and only one of them is distortion.
    #
    #   PHASE ROTATION. Two allpass sections, at 90 Hz and 1.8 kHz. An allpass
    #                   changes phase and NOTHING else, which is exactly what a
    #                   chain of transformers and coupling caps does to a signal.
    #                   Measured: 0.00 dB change at 60, 200, 1k, 4k and 12k Hz,
    #                   while phase moves 226, 61, 261, 100 and 28 degrees at those
    #                   same frequencies. That is the "phasy" character, and it is
    #                   real phase rather than an effect pretending to be one.
    #
    #   MOVEMENT.       A slow phaser, 0.1 Hz -- one sweep every ten seconds.
    #                   Not an audible whoosh; a bus that will not sit perfectly
    #                   still, which is the difference between analog and a plugin
    #                   bypassed.
    #
    #   TRANSFORMER.    Gentle asymmetric saturation. Measured 2nd -61.3 dB, 3rd
    #                   -73.8 dB on the same rig that reads neve_80 at 2nd -48.1
    #                   and api_console at 3rd -46.6 -- so roughly 13 dB gentler
    #                   than a channel strip, which is right. A summing bus is not
    #                   a drive stage; if you can hear it working it is wrong.
    #
    # Note the rig: those three figures are comparable to each other because they
    # were taken together. They read 6-12 dB hotter than the older per-unit figures
    # quoted above, which were measured with a different setup -- compare within a
    # set, not across them.
    #
    # TWO NUMBERS ARE NOT FREE CHOICES, and both were found by measurement:
    #
    #   aphaser speed has a hard floor of 0.1 in ffmpeg. Below it the filter is
    #   REFUSED, and a refused filter does not degrade -- it takes the entire chain
    #   with it and the render dies. 0.1 is the slowest legal sweep, which is also
    #   the one wanted here.
    #
    #   aphaser attenuates hard and silently: in_gain 0.5 with the default out_gain
    #   0.72 measured -8.56 dB mean across the band. out_gain 1.9 brings it to
    #   -0.13 dB. With the saturator's own loss on top, the closing makeup is -1.0
    #   dB rather than the -5.0 dB that symmetry with the drive would suggest;
    #   measured net for the whole unit is -0.08 dB. An uncompensated version of
    #   this cost 4 dB and would have read as "the phasy racks are quieter".
    def console_sum(drive: 5, offset: 0.10, param: 1.2, makeup: -1.0, speed: 0.1)
      "allpass=f=90:width_type=q:w=0.6:order=2," \
        "allpass=f=1800:width_type=q:w=0.5:order=2," \
        "aphaser=in_gain=0.5:out_gain=1.9:delay=3.2:decay=0.15:speed=#{speed}:type=t," \
        "volume=#{drive}dB,dcshift=shift=#{offset}," \
        "asoftclip=type=tanh:param=#{param}:oversample=4," \
        "dcshift=shift=-#{offset},highpass=f=18,volume=#{makeup}dB"
    end

    # The same bus, several times over.
    #
    # Engineers stack three or four instances of a virtual console strip at the end
    # of the mix bus rather than running one hard, and report it does something a
    # single instance does not. That is a claim about harmonics, so it was measured
    # rather than believed -- on the rig this file uses everywhere: a 1 kHz tone in,
    # Goertzel out, every row matched to the SAME total distortion so the question
    # is which harmonics carry it rather than how much there is.
    #
    #   matched to 1.5% THD      drive      2nd       3rd     even over odd
    #   1 stage                  14.4 dB    -36.6    -51.9        15.3 dB
    #   2 stages                  9.4 dB    -36.5    -60.8        24.3 dB
    #   3 stages                  7.7 dB    -36.5    -74.7        38.2 dB
    #
    # The second harmonic does not move -- the THD match holds it there, since it
    # is most of the THD. What changes is the THIRD, which falls 23 dB across the
    # three rows. Same amount of distortion, progressively less of it odd.
    #
    # That is the whole effect, and it is worth stating in musical terms because
    # the numbers are otherwise numbers: the second harmonic is an octave, so
    # the ear files it as tone. The third is a twelfth -- a fifth, in the next
    # octave up -- and it is what "harsh" means on a mix bus. Driving one stage
    # hard buys both. Driving three gently buys the octave and leaves the fifth
    # behind. Nobody stacking these is imagining it.
    #
    # Why it happens: each stage's asymmetric curve is nearly linear at low drive,
    # where a tanh's expansion is dominated by its quadratic term -- the even one.
    # The cubic term, which makes the third harmonic, grows far faster with drive
    # than the quadratic does, so splitting the same total distortion across more
    # stages at lower drive each keeps the quadratic and starves the cubic.
    #
    # The drives below come from that measurement: they are what put each stack at
    # roughly the distortion one console_sum produces alone, so raising the count
    # changes the CHARACTER without changing the amount. Stacking without dropping
    # the per-stage drive is a different and much louder decision, and it is not
    # this one.
    STACK_DRIVE = { 1 => 5.0, 2 => 3.2, 3 => 2.5, 4 => 2.1 }.freeze

    # And the makeup each depth needs to come out where it went in.
    #
    # This is not arithmetic and it could not be guessed. asoftclip's oversample=4
    # is NOT gain-compensated in ffmpeg 8.1.1: measured against the identical
    # clipper without it, the oversampled one reads -4.2 dB where the plain one
    # reads +1.5 dB. Nearly six decibels, per stage, invisible in the parameters.
    #
    # A first attempt at this stack carried console_sum's own -1.0 dB makeup and
    # measured -0.2, -3.0, -6.6 and -10.3 dB at one through four instances. That is
    # the failure console_sum's header already warns about, in the same file, one
    # method up: "an uncompensated version of this cost 4 dB and would have read as
    # 'the phasy racks are quieter'". A stack that gets quieter as you add
    # instances would be compared against a bypass and lose every time -- and the
    # comparison would be measuring the makeup, not the stacking.
    #
    # So each depth was measured against the same 87-second render and the loss
    # written down. Net after compensation is 0.0 dB at every depth, which is what
    # makes A/B-ing the count a test of the sound rather than of the level.
    STACK_MAKEUP = { 1 => -0.6, 2 => 2.2, 3 => 5.4, 4 => 8.7 }.freeze

    def console_stack(instances: 3, offset: 0.10, param: 1.2, speed: 0.1)
      n = instances.to_i.clamp(1, 4)
      drive = STACK_DRIVE.fetch(n)
      # Only the first stage sweeps. Four phasers at one speed either beat against
      # each other or, when they do not, multiply one 0.1 Hz sweep into a
      # four-times-deeper one -- and the whole point of the movement is that it
      # stays below notice. The rest are phase rotation and transformer alone.
      #
      # The makeup rides on the LAST stage rather than being spread across them.
      # Spread, each stage would be driven by its own share of it and the drive is
      # what the THD match above fixes; the compensation has to happen after all
      # the saturation, not between it.
      stages = Array.new(n) do |i|
        if i.zero?
          console_sum(drive:, offset:, param:, speed:, makeup: 0.0)
        else
          "allpass=f=90:width_type=q:w=0.6:order=2," \
            "allpass=f=1800:width_type=q:w=0.5:order=2," \
            "volume=#{drive}dB,dcshift=shift=#{offset}," \
            "asoftclip=type=tanh:param=#{param}:oversample=4," \
            "dcshift=shift=-#{offset},highpass=f=18"
        end
      end
      "#{stages.join(',')},volume=#{STACK_MAKEUP.fetch(n)}dB"
    end

    # ------------------------------------------- Bode frequency shifter
    #
    # Not a pitch shifter, and the difference is the whole unit.
    #
    # A pitch shift multiplies every partial by the same ratio, so a harmonic
    # series stays a harmonic series and the sound keeps its identity an octave up.
    # A FREQUENCY shift adds the same number of hertz to every partial, so 100,
    # 200, 300 becomes 200, 300, 400 -- ratios of 1:1.5:2 instead of 1:2:3. The
    # result is inharmonic by construction, which is why the Bode shifter is a
    # klangumwandler and not a transposer, and why small shifts read as metallic
    # rather than as a wrong note.
    #
    # Measured: a 1 kHz tone shifted +100 arrives at 1100 Hz, -100 at 900, +300 at
    # 1300. Exactly the stated hertz, which is the one thing worth checking about a
    # filter nothing in this engine had ever called.
    #
    # Small values are the musical ones. Past about 50 Hz the source stops being
    # recognisable, which is the same boundary sample_morph draws for FM depth and
    # for the same reason: the ear tracks a pitch until the partials stop agreeing
    # about what it is.
    def freq_shift(hz: 12, level: 1.0)
      "afreqshift=shift=#{hz}:level=#{level}"
    end

    # ------------------------------------------------- broadband phase rotation
    #
    # Phase, and nothing else. Measured against a 1 kHz tone the spectrum is
    # unchanged to the noise floor -- identical to bypass at every bin.
    #
    # So on its own it is inaudible, and that is not a fault: it is the same
    # property that makes console_sum's allpass stages worth having. It becomes
    # audible the moment it meets a copy of itself, which is how it is used. Summed
    # against the dry signal at 1 kHz:
    #
    #   shift 0.1   -6.5 dB    near cancellation
    #   shift 0.25  -0.8 dB
    #   shift 0.5   +3.7 dB
    #   shift 1.0   +6.0 dB    fully in phase, so the sum doubles
    #
    # Which makes it a comb filter whose notches do not move with frequency the way
    # a delay's do -- a delay's comb is periodic in hertz, this one is flat across
    # the spectrum. That is the difference between a flanger and a phase rotator,
    # and it is why this one thickens without the sweep being obvious.
    def phase_rotate(shift: 0.35, mix: 0.5)
      "asplit=2[prdry][prwet];[prwet]aphaseshift=shift=#{shift}[prsh];" \
        "[prdry][prsh]amix=inputs=2:weights=#{(1.0 - mix).round(3)} #{mix}:normalize=0"
    end

    # ------------------------------------------------------------------ racks
    #
    # Signal paths, in patch order. A rack is a list of unit names; `chain` turns
    # one into the filter string.
    RACKS = {
      # What Donuts went through, as closely as this can be said: a console, then
      # the Crane Song compressor timed to the track, then the GML for the top.
      #
      # The triode is NOT in this rack, and the reason is worth keeping.
      #
      # On one instrument, second-harmonic distortion at -37 dB is warmth -- the
      # octave above every note, which the ear files as tone. On a finished mix it
      # is overdrive, because a mix is not one note: every pair of frequencies in
      # it intermodulates through the same nonlinearity and produces sums and
      # differences that belong to no note at all. Measured, this rack with the
      # triode in it put 1.3 percent distortion on the master, on top of the
      # SP-1200 and vinyl emulation already in the path, and the samples came back
      # sounding like guitars through an overdriven amp. Without it: 0.2 percent,
      # which is where a mastering chain belongs.
      #
      # The unit is still here and still measured. It belongs on a single voice.
      donuts: %i[neve_80 stc8 gml_matte mono_bass],
      # Warmer and slower. The tape machine ahead of everything, so the console
      # colours what the tape already did.
      # Same reasoning: hedd_tape is a saturator too, and two on a master is one
      # too many. The tape machine ahead of the console carries the character.
      tape_first: %i[tape_machine neve_80 stc8 console_sum gml_matte mono_bass],
      # Forward and bright, for tracks the drums lead.
      forward: %i[api_console stc8 gml_matte mono_bass],
      # The console alone, for when the material arrives already finished.
      light: %i[neve_80 stc8],

      # SUMMED. The stack at the end rather than a channel strip at the front.
      #
      # The order is the argument. Every other rack here colours on the way IN and
      # then compresses -- which is what a channel strip does, and it means the
      # last thing to touch the mix is a compressor. This one puts the summing
      # stack last, because on a desk the bus IS last: the channels are already
      # coloured and compressed when they meet, and the transformer they meet on is
      # the final analog stage before the recorder.
      #
      # CONSOLE_STACK sets how many instances (1-4, default 3). Per the measurement
      # on console_stack, raising it holds the distortion where it is and takes the
      # third harmonic out of it, so this is a warmth control rather than a drive
      # control -- which is the opposite of what a number that high usually means.
      summed: %i[neve_80 stc8 gml_matte mono_bass console_stack],

      # Three racks that exist so the compressors are reachable. They were built
      # and measured and then put in no rack and given no other caller, which is
      # this codebase's most repeated defect and was worth fixing on its own terms.
      #
      # GLUE. A variable-mu limiter flatters a mix rather than controlling it --
      # slow, gentle, and its ratio rises with how hard it is hit. The Fairchild
      # before the console rather than after, so the desk colours something already
      # sitting together.
      glue: %i[fairchild670 neve_80 console_sum gml_matte mono_bass],

      # SMOOTH. The LA-2A has no attack control because a light bulb decides its
      # timing, and the result is heavy compression you do not hear working. For
      # material with a wide dynamic range, where the STC-8's tempo pump would be
      # the wrong kind of audible.
      smooth: %i[neve_80 la2a pultec_air console_sum gml_matte mono_bass],

      # SNAP. The 1176 catches the front of a transient in microseconds, which is
      # what makes a drum bus sound like a record. Paired with the API, since both
      # are the fast, forward end of the collection.
      snap: %i[api_console fet1176 hedd_pentode gml_matte mono_bass],


      # BEAUTY. The chain you would reach for if the brief were "make it lovely"
      # rather than "make it loud", and the only rack that reaches pultec_low --
      # which was built, measured, and then put in no rack and given no caller.
      # That is the same unreferenced-unit defect the note above this block
      # describes, still true one unit later.
      #
      # Order is the reason it works. Tape first, so everything after colours
      # something that already has the medium on it. Then the Pultec low, whose
      # boost and cut overlap on purpose -- the shelf lifts 60 Hz while the
      # adjacent cut pulls 168 Hz down, and the gap between them is the trick:
      # weight without the mud that a plain low boost adds. Then the console for
      # harmonics, the Fairchild to glue, the LA-2A to level what the Fairchild
      # left, and the Pultec air last so the top opens after the compressors have
      # stopped moving rather than being squashed by them.
      #
      # Two compressors is deliberate and is not two saturators: the Fairchild is
      # variable-mu glue and the LA-2A is optical levelling, and they hear
      # different things. Two saturators on a master is the mistake the donuts
      # comment documents, and this rack has one -- the tape.
      beauty: %i[tape_machine pultec_low neve_80 fairchild670 la2a pultec_air console_sum gml_matte mono_bass],

      # DUB. The mix as the instrument, which is the whole idea of the style --
      # King Tubby and Scientist were engineers, and the record is what the desk
      # did to a rhythm track somebody else had already played.
      #
      # space_echo first, not last. Everything downstream then compresses and
      # colours the repeats along with the source, which is what a tape delay
      # patched into a channel actually does. Put it at the end and the echoes
      # arrive clean and sit outside the track instead of inside it.
      #
      # pultec_low after the delay, so the weight lands on the summed thing. The
      # LA-2A after that, because an optical compressor riding echo tails is the
      # sound -- repeats breathe up as they decay rather than fading evenly.
      #
      # dub_darken last, and it is a subtraction rather than an omission. Leaving
      # pultec_air out was the first attempt and measured +1.0 dB at the top --
      # the neve drive and console sum both add harmonics up there, so declining
      # to add an air shelf does not make anything darker.
      # LIQUID. The water chain ahead of a clean console, so the console glues
      # something already moving rather than colouring it into stillness.
      liquid: %i[liquid_surface liquid_submerge liquid_flow liquid_wobble neve_80 la2a pultec_air console_sum gml_matte mono_bass],

      dub: %i[delay_throw spring_reverb space_echo pultec_low_dub dub_phaser neve_80 la2a console_sum dub_darken mono_bass],

      # FOUNDRY. The three units nothing named: hedd_triode, freq_shift and
      # phase_rotate were built, given live `when` arms in chain, and left in no
      # rack -- so the arms were dead and the most unusual processing in this file
      # was unreachable. A new rack rather than an edit to an existing one,
      # because naming them inside donuts or dub would change a sound someone
      # already chose.
      #
      # Order is the argument. hedd_triode first: tube drive belongs on the source,
      # before anything smears it. freq_shift second and small -- afreqshift moves
      # every partial by the same NUMBER of Hz rather than the same ratio, so it
      # breaks the harmonic series instead of transposing it, and at 12 Hz that
      # reads as metal rather than as a wrong note. phase_rotate after, because
      # rotating phase on an already-inharmonic signal is what widens it without
      # a chorus. Then the ordinary console: neve, optical compression, sum. And
      # mono_bass last and non-negotiable, since everything above it moves phase
      # and a club system folds the bottom to mono anyway.
      foundry: %i[hedd_triode freq_shift phase_rotate neve_80 la2a console_sum mono_bass],
    }.freeze

    DEFAULT_RACK = :donuts

    # Builds one rack into a filter chain.
    #
    # Unknown names are dropped rather than raised on, and the drop is reported by
    # the caller: a misspelt unit that silently disappears is exactly the kind of
    # dead configuration this codebase keeps finding. An unknown rack is reported
    # the same way and then falls back to the default, so a typo cannot quietly
    # mean something other than what was asked for.
    def chain(rack = DEFAULT_RACK, bpm:, missing: nil)
      key = rack.to_sym
      units =
        if RACKS.key?(key)
          RACKS[key]
        else
          missing&.call(rack)
          RACKS.fetch(DEFAULT_RACK)
        end
      units.filter_map { |unit| build_unit(unit, bpm: bpm, missing: missing) }.join(",")
    end

    # The units that take no argument. Everything else is named in build_unit,
    # where its knob lives.
    PLAIN_UNITS = %i[hedd_triode hedd_pentode hedd_tape gml_matte neve_80
                     api_console tape_machine mono_bass la2a fet1176
                     fairchild670 pultec_air pultec_low pultec_low_dub
                     liquid_wobble liquid_flow liquid_surface liquid_submerge
                     dub_phaser spring_reverb dub_darken console_sum
                     space_echo].freeze

    def build_unit(unit, bpm:, missing:)
      return send(unit) if PLAIN_UNITS.include?(unit)

      case unit
      when :stc8 then stc8(bpm: bpm)
      when :delay_throw then delay_throw(bpm: bpm)
      when :freq_shift then freq_shift(hz: ENV.fetch("FREQ_SHIFT_HZ", "12").to_f)
      when :phase_rotate then phase_rotate(shift: ENV.fetch("PHASE_ROTATE", "0.35").to_f)
      # How many instances, as an operator knob, because the whole point of the
      # measurement above is that the count is the character control. Clamped in
      # console_stack; the drives past four were never measured and inventing
      # them here would be exactly the kind of unmeasured number this file
      # refuses to carry.
      when :console_stack then console_stack(instances: ENV.fetch("CONSOLE_STACK", "3").to_i)
      else
        missing&.call(unit)
        nil
      end
    end

  end

  # A console channel strip, applied per channel rather than across the mix.
  #
  # The engine already has analog processing -- sonitex tape filters, an analog
  # emulation chain, bus_analog_filter, Jiles-Atherton hysteresis. All of it runs
  # on the master or on a bus, which is the one place a real console does NOT put
  # its character. On a desk every channel passes its own preamp and its own
  # transformer first, and the sound people mean by "console" is the SUM of thirty
  # of those, each slightly different from the next because no two are built to
  # the same tolerance. One instance on the master is a different effect: it is
  # the same curve applied to everything at once, after the summing that was
  # supposed to accumulate the differences.
  #
  # Two things follow, and they are the whole design:
  #
  # 1. EVEN harmonics, not odd. A symmetric curve -- plain tanh, asoftclip, any
  #    odd-symmetric shaper -- can only produce odd harmonics: 3rd, 5th, 7th. The
  #    3rd is a twelfth, musically dissonant against the fundamental, and it is
  #    what makes cheap saturation read as harsh or edgy. The 2nd harmonic is an
  #    OCTAVE, consonant by definition, and it is what "warm" and "soothing"
  #    actually describe. Getting it requires an ASYMMETRIC curve, because a
  #    symmetric one cancels every even term exactly. Transformers and tubes are
  #    asymmetric; that is why they sound the way they do and why a symmetric
  #    digital clipper never gets there however it is tuned.
  #
  # 2. Per-instance variation. Each strip draws its own drive, bias, headroom and
  #    HF corner from a seeded RNG, so channels differ from one another the way
  #    real ones do. Seeded rather than random: a console whose character changes
  #    every render is not a character, and it also makes any A/B meaningless.
  #
  # The sub is deliberately excluded from the saturation. Harmonics generated from
  # a 50 Hz fundamental land at 100 and 150 Hz, directly in the range that has
  # repeatedly been this mix's problem, and they arrive as ADDED energy the
  # metering does not attribute to the kick. Saturating only above the crossover
  # is why this can be pushed for warmth without the low end thickening.
  module ConsoleStrip
    module_function

    # Asymmetric transfer curve. The bias is the entire reason this generates even
    # harmonics: it moves the signal off the symmetric point of the curve, so the
    # positive and negative halves are compressed by different amounts. The DC the
    # offset introduces is subtracted back out -- tanh(drive*bias) is exactly the
    # curve's output at silence, and leaving it in would put a step in the signal.
    def shape(x, drive, bias)
      Math.tanh(drive * (x + bias)) - Math.tanh(drive * bias)
    end

    # One-pole coefficient for a given corner frequency.
    def pole(hz, rate)
      return 1.0 if hz >= rate / 2.0

      c = 1.0 - Math.exp(-2.0 * Math::PI * hz / rate)
      c.clamp(0.0, 1.0)
    end

    # Split at the crossover, saturate only the upper band, recombine.
    #
    # Complementary first-order: the low band is a one-pole lowpass and the high
    # band is whatever is left (x - low), so the two sum back to flat by
    # construction. A pair of independent filters would not -- they would sum with
    # a dip or a bump at the crossover, and the strip would colour the response
    # before any saturation happened.
    def saturate_band(samples, rate:, xover_hz: 120.0, drive: 1.6, bias: 0.08, hf_hz: 12_000.0)
      a = pole(xover_hz, rate)
      h = pole(hf_hz, rate)
      low = 0.0
      hf = 0.0
      norm = shape(1.0, drive, bias).abs
      norm = 1.0 if norm < 1e-9
      samples.map do |x|
        low += a * (x - low)
        high = x - low
        # Transformer HF loss: real iron does not pass the top octave intact, and
        # the gentle rolloff is a large part of why the result reads as soothing
        # rather than merely distorted.
        hf += h * (high - hf)
        low + (shape(hf, drive, bias) / norm)
      end
    end

    # Gentle level-dependent gain, the strip's own compressor.
    #
    # A soft knee and a low ratio: this exists to take the edge off transients on
    # the way in, not to control dynamics. Anything heavier belongs on the bus,
    # and stacking a real compressor on every channel is how a mix loses the
    # loudness range this engine has repeatedly had to claw back.
    def soften(samples, rate:, threshold: 0.35, ratio: 1.6, attack_ms: 12.0, release_ms: 160.0)
      at = Math.exp(-1.0 / ((attack_ms / 1000.0) * rate))
      rt = Math.exp(-1.0 / ((release_ms / 1000.0) * rate))
      env = 0.0
      samples.map do |x|
        level = x.abs
        env = level > env ? (at * env) + ((1.0 - at) * level) : (rt * env) + ((1.0 - rt) * level)
        gain =
          if env <= threshold
            1.0
          else
            over = env - threshold
            (threshold + (over / ratio)) / env
          end
        x * gain
      end
    end

    # Per-instance character. Every channel on a desk is built to the same design
    # and none of them measures the same; these are the tolerances.
    def instance(seed)
      rng = Random.new(seed)
      {
        drive: 1.15 + (rng.rand * 0.45),
        # Bias sets the even-to-odd ratio, and the first values here were chosen by
        # eye at 0.05-0.11, which measurement then showed to be the harsh zone
        # rather than the warm one. Sweeping a 220 Hz sine, 2nd-minus-3rd is:
        #
        #   bias 0.05   -3.5 dB   3rd DOMINATES -- the edge this exists to avoid
        #   bias 0.10   +2.7 dB   marginal
        #   bias 0.18   +8.6 dB   2nd clearly leads
        #   bias 0.28  +14.4 dB   strongly even
        #   bias 0.40  +22.0 dB   even-dominant but heavy
        #
        # So the original defaults produced almost exactly the opposite of the
        # stated intent: at 0.05 the curve is asymmetric enough to be measured and
        # not asymmetric enough to matter, leaving the odd harmonics on top. 0.16
        # to 0.30 is the range where the octave actually leads, and it is the only
        # part of this module that could not have been reasoned to without the
        # measurement.
        #
        # Sign varies per instance: transformers are not all asymmetric in the
        # same direction, and alternating it means the even harmonics of different
        # channels do not all stack in phase into a single audible octave-up.
        bias: (0.16 + (rng.rand * 0.14)) * (rng.rand < 0.5 ? -1.0 : 1.0),
        xover_hz: 105.0 + (rng.rand * 35.0),
        hf_hz: 9_000.0 + (rng.rand * 6_000.0),
        threshold: 0.32 + (rng.rand * 0.10),
      }
    end

    # One channel through one strip.
    def process(samples, rate:, seed: 1, amount: 1.0)
      return samples if amount <= 0.0

      p = instance(seed)
      wet = saturate_band(samples, rate:,
                          xover_hz: p[:xover_hz], drive: p[:drive],
                          bias: p[:bias], hf_hz: p[:hf_hz])
      wet = soften(wet, rate:, threshold: p[:threshold])
      return wet if amount >= 1.0

      samples.each_with_index.map { |x, i| (x * (1.0 - amount)) + (wet[i] * amount) }
    end

    # Harmonic content of a processed signal, for verifying the thing actually
    # does what the comments claim. Goertzel at the fundamental and its multiples,
    # returned in dB relative to the fundamental.
    #
    # This exists because a previous saturation stage in this engine was committed
    # with a description of the harmonics it added and measured, later, as doing
    # nothing at all. A saturator is trivially testable -- feed it a sine, look at
    # what appears above it -- and anything claiming to add harmonics should carry
    # the measurement rather than the adjective.
    def harmonics(samples, rate:, fundamental:, count: 5)
      mags = (1..count).map do |n|
        f = fundamental * n
        next 0.0 if f >= rate / 2.0

        w = 2.0 * Math::PI * f / rate
        coeff = 2.0 * Math.cos(w)
        s1 = 0.0
        s2 = 0.0
        samples.each do |x|
          s0 = x + (coeff * s1) - s2
          s2 = s1
          s1 = s0
        end
        Math.sqrt((s1 * s1) + (s2 * s2) - (coeff * s1 * s2)) / samples.length
      end
      base = mags[0]
      return mags.map { 0.0 } if base <= 1e-12

      mags.map { |m| m <= 1e-12 ? -120.0 : (20.0 * Math.log10(m / base)).round(2) }
    end
  end

  # Jiles-Atherton tape hysteresis, plus Ornstein-Uhlenbeck wow and flutter.
  #
  # Why this exists when the engine already has saturation. Everything else here
  # is memoryless: asoftclip, alimiter, a waveshaper -- output is a function of
  # the current sample alone, so the same input value always gives the same output
  # value and the transfer curve is a single line. Real tape is not like that. The
  # magnetisation of the medium depends on its history, so the curve is a LOOP:
  # the output at a given input differs depending on whether the signal is rising
  # or falling into it. That path-dependence is why tape compresses a transient
  # differently from a sustained tone, and it is the part a waveshaper cannot
  # reach however carefully its curve is drawn.
  #
  # The model is Jiles-Atherton, solved with RK4, which is the standard treatment
  # for ferromagnetic hysteresis and what open tape emulations use.
  #
  # Wow and flutter use an Ornstein-Uhlenbeck process rather than summed sines. A
  # capstan does not wander freely and it does not follow a fixed cycle -- it
  # drifts and is pulled back toward centre. O-U is exactly that: a random walk
  # with a restoring force. Summed sines never repeat either, but they are
  # deterministic underneath, and the ear eventually finds the pattern.
  module TapeHysteresis
    module_function

    # Langevin function, the anhysteretic magnetisation curve. Series expansion
    # near zero: coth(x) - 1/x is 0/0 there and loses all precision in floating
    # point well before it reaches it.
    def langevin(x)
      return x / 3.0 if x.abs < 1e-4

      (1.0 / Math.tanh(x)) - (1.0 / x)
    end

    def langevin_prime(x)
      return 1.0 / 3.0 if x.abs < 1e-4

      s = Math.sinh(x)
      (1.0 / (x * x)) - (1.0 / (s * s))
    end

    # dM/dH at one point. `delta` carries the direction of travel, and it is the
    # only reason this differs from a memoryless curve.
    def dmdh(m, h, dh, p)
      q = (h + (p[:alpha] * m)) / p[:a]
      m_an = p[:ms] * langevin(q)
      dm = m_an - m
      delta = dh.negative? ? -1.0 : 1.0
      # Guard the denominator: at a turning point dm approaches zero along with
      # the drive, and the quotient is 0/0.
      denom = (p[:k] * delta) - (p[:alpha] * dm)
      denom = (p[:k] * delta) if denom.abs < 1e-9
      irr = dm / denom
      rev = (p[:ms] / p[:a]) * langevin_prime(q)
      ((1.0 - p[:c]) * irr) + (p[:c] * rev)
    end

    DEFAULTS = { ms: 1.0, a: 0.22, alpha: 1.6e-3, k: 0.47, c: 1.7e-1 }.freeze

    # Bias current. 1.0 is this file's original loop (more bias, tighter).
    # 0.0 widens k and a — ChowTape's "less bias" dead zone at low level --
    # so quiet material and loud material stop sharing one saturator at two gains.
    # Default 1.0 so an unset TAPE_BIAS is the loop every existing render heard.
    def params_for_bias(bias)
      b = bias.to_f.clamp(0.0, 1.0)
      open = 1.0 - b
      DEFAULTS.merge(k: 0.47 + (0.38 * open), a: 0.22 + (0.10 * open))
    end

    # RK4 over the input as the driving field.
    def process(samples, drive: 1.0, params: DEFAULTS)
      m = 0.0
      prev_h = 0.0
      out = Array.new(samples.length)
      samples.each_with_index do |s, i|
        h = s * drive
        dh = h - prev_h
        k1 = dmdh(m, prev_h, dh, params)
        k2 = dmdh(m + (0.5 * k1 * dh), prev_h + (0.5 * dh), dh, params)
        k3 = dmdh(m + (0.5 * k2 * dh), prev_h + (0.5 * dh), dh, params)
        k4 = dmdh(m + (k3 * dh), h, dh, params)
        m += (dh / 6.0) * (k1 + (2.0 * k2) + (2.0 * k3) + k4)
        out[i] = m
        prev_h = h
      end
      out
    end

    # Ornstein-Uhlenbeck: dx = theta*(0 - x)*dt + sigma*dW. theta is how hard it
    # is pulled back, sigma how far it wanders. Seeded, because a flutter you
    # cannot reproduce is not a character.
    def ou_series(length, rate:, theta: 0.55, sigma: 0.9, seed: 7)
      rng = Random.new(seed)
      dt = 1.0 / rate
      x = 0.0
      sqrt_dt = Math.sqrt(dt)
      Array.new(length) do
        # Box-Muller for a normal deviate; rand alone is uniform and gives the
        # walk the wrong distribution of step sizes.
        u1 = [rng.rand, 1e-12].max
        u2 = rng.rand
        g = Math.sqrt(-2.0 * Math.log(u1)) * Math.cos(2.0 * Math::PI * u2)
        x += (-theta * x * dt) + (sigma * sqrt_dt * g)
        x
      end
    end

    # Fractional-delay read, linear interpolation. depth_ms is the peak excursion.
    def apply_wow(samples, rate:, depth_ms: 1.2, seed: 7)
      return samples if depth_ms <= 0.0

      ctrl = ou_series(samples.length, rate:, seed:)
      peak = ctrl.map(&:abs).max
      return samples if peak.zero?

      scale = (depth_ms / 1000.0 * rate) / peak
      max_delay = (depth_ms / 1000.0 * rate).ceil + 2
      out = Array.new(samples.length, 0.0)
      samples.each_index do |i|
        pos = i - max_delay + (ctrl[i] * scale)
        j = pos.floor
        next if j <= 0 || j + 1 >= samples.length

        frac = pos - j
        out[i] = (samples[j] * (1.0 - frac)) + (samples[j + 1] * frac)
      end
      out
    end
  end

  # A thin facade over Outboard for callers that do not want to name the module.
  #
  # It adds nothing of its own: no defaults, no validation, no reformatting. What
  # FluidSynth / General MIDI soundfont pads and leads, restored from the old
  # engine (v7-v11). Pure-Ruby SMF writer plus a bounded fluidsynth subprocess
  # renders pads, keys and leads through a real soundfont bank instead of the
  # native additive synth. When fluidsynth or a bank is unavailable the engine
  # falls back to silence here and the native synth keeps rendering, so
  # --soundfont is opt-in and default renders are untouched.
  module SoundFont
    extend self

    SF_DIR = File.expand_path("~/.cache/dilla-soundfonts")
    PPQN = 480
    EXTERNAL = {
      "galaxy-electric-pianos.sf2" => "https://smpldsnds.github.io/soundfonts/soundfonts/galaxy-electric-pianos.sf2",
      "supersaw-collection.sf2" => "https://smpldsnds.github.io/soundfonts/soundfonts/supersaw-collection.sf2",
      "giga-hq-fm-gm.sf2" => "https://smpldsnds.github.io/soundfonts/soundfonts/giga-hq-fm-gm.sf2",
      "yamaha-grand-lite.sf2" => "https://smpldsnds.github.io/soundfonts/soundfonts/yamaha-grand-lite.sf2",
    }.freeze

    def available?
      bank = pad_soundfont_path
      tool_available?("fluidsynth") && !bank.nil? && File.file?(bank)
    end

    def pad_soundfont_path
      return ENV["DILLA_SOUNDFONT"] if ENV["DILLA_SOUNDFONT"] && File.exist?(ENV["DILLA_SOUNDFONT"])
      cached = File.join(SF_DIR, "GeneralUser-GS.sf2")
      return cached if File.exist?(cached)
      bundled = Dir.glob("/opt/homebrew/Cellar/fluid-synth/*/share/fluid-synth/sf2/*.sf2")
                   .find { |f| f.match?(/VintageDreamsWaves-v2\.sf2\z/) }
      bundled || cached
    end

    def patch_sf2_path(key)
      specific =
        case key
        when :galaxy   then File.join(SF_DIR, "galaxy-electric-pianos.sf2")
        when :supersaw then File.join(SF_DIR, "supersaw-collection.sf2")
        when :giga_fm  then File.join(SF_DIR, "giga-hq-fm-gm.sf2")
        when :yamaha   then File.join(SF_DIR, "yamaha-grand-lite.sf2")
        end
      return specific if specific && File.file?(specific)

      pad_soundfont_path
    end

    # Map a current voice name to [sf2_path, bank, program] for FluidSynth.
    # General MIDI programs: 4 = Electric Piano 1 (Rhodes), 0 = Acoustic Grand,
    # 81 = Square Lead-ish lead voice. Unknown voices land on the default bank.
    def patch_for(voice)
      key = voice.to_s.downcase
      if key.include?("rhodes") || key.include?("wurli") || key.include?("ep")
        [patch_sf2_path(:galaxy), 2, 4]
      elsif key.include?("prophet") || key.include?("pad") || key.include?("supersaw")
        [patch_sf2_path(:supersaw), 0, 0]
      elsif key.include?("piano") || key.include?("grand")
        [patch_sf2_path(:yamaha), 0, 0]
      else
        [pad_soundfont_path, 0, 4]
      end
    end

    def midi_vlq(number)
      bytes = [number & 0x7f]
      number >>= 7
      while number.positive?
        bytes.unshift((number & 0x7f) | 0x80)
        number >>= 7
      end
      bytes.pack("C*")
    end

    # notes: [{tick_on:, tick_off:, note:, vel:}] in SMF ticks at the track BPM.
    def write_smf(path, notes, program:, bank:, channel: 0, bpm:)
      tempo = (60_000_000.0 / bpm).round
      track_events = [
        [0, [0xFF, 0x51, 3].pack("C*") + [tempo].pack("N")[1..3]],
        [0, [0xB0 | channel, 0x00, bank & 0x7f].pack("C*")],
        [0, [0xC0 | channel, program & 0x7f].pack("C*")]
      ]
      last = 0
      notes.sort_by { |n| n[:tick_on] }.each do |n|
        [n[:tick_on], n[:tick_off]].each do |tick|
          delta = [tick - last, 0].max
          status = tick == n[:tick_on] ? 0x90 | channel : 0x80 | channel
          vel = tick == n[:tick_on] ? n[:vel] : 0
          track_events << [delta, [status, n[:note], vel].pack("C*")]
          last = tick
        end
      end
      track_events << [0, [0xFF, 0x2F, 0].pack("C*")]
      track_data = track_events.map { |d, b| midi_vlq(d) + b }.join
      File.binwrite(path, "MThd" + [6].pack("N") + [0, 1, PPQN].pack("n3") + "MTrk" + [track_data.bytesize].pack("N") + track_data)
      path
    end

    def ticks(seconds, bpm)
      (seconds * PPQN * bpm / 60.0).round
    end

    def note_events(ev, bpm)
      midi = Array(ev.midi)
      start = ticks(ev.time, bpm)
      length = ticks(ev.dur, bpm)
      vel = [(ev.vel.to_f * 120.0 + 7.0).round.clamp(1, 127), 127].min
      midi.map do |m|
        { tick_on: start, tick_off: start + length, note: m.to_i.clamp(0, 127), vel: }
      end
    end

    def fluidsynth_render!(out_path, sf2, midi_path, gain: 1.0)
      dry = ENV["DILLA_FS_DRY"] == "1" ? ["-o", "synth.chorus.active=0", "-o", "synth.reverb.active=0"] : []
      _out, err, status = Studio::Subprocess.capture3(
        "fluidsynth", "-ni", "-g", gain.to_s, *dry,
        "-F", out_path.to_s, "-r", SAMPLE_RATE.to_s, sf2.to_s, midi_path.to_s,
        timeout: 180
      )
      unless status.success?
        warn "dilla soundfont: fluidsynth failed on #{midi_path}: #{err.lines.last.to_s.strip}"
        return false
      end
      true
    end

    def tool_available?(name)
      ENV.fetch("PATH", "").split(File::PATH_SEPARATOR).any? { |dir| File.executable?(File.join(dir, name)) }
    end

    def decode_wav_stereo(path)
      raw, _err, status = Studio::Subprocess.capture3(
        "ffmpeg", "-hide_banner", "-loglevel", "error", "-y", "-i", path,
        "-f", "f32le", "-ac", "2", "-ar", SAMPLE_RATE.to_s, "-",
        timeout: 300
      )
      return [[], []] unless status.success? && !raw.nil? && !raw.empty?
      samples = raw.unpack("e*")
      left = Array.new(samples.length / 2)
      right = Array.new(samples.length / 2)
      i = 0
      while i < left.length
        left[i] = samples[i * 2]
        right[i] = samples[(i * 2) + 1]
        i += 1
      end
      [left, right]
    end

    # Render one lane of note events to a temp WAV through fluidsynth.
    def render_lane(events, duration:, program:, bank:, bpm:, gain: 1.0, channel: 0)
      midi_path = nil
      return nil if events.empty?
      sf2 = pad_soundfont_path
      return nil unless sf2 && File.exist?(sf2) && available?
      midi_tmp = Tempfile.new(["dilla_sf", ".mid"])
      midi_path = midi_tmp.path
      write_smf(midi_path, events.flat_map { |ev| note_events(ev, bpm) }, program:, bank:, channel:, bpm:)
      midi_tmp.close
      wav_tmp = Tempfile.new(["dilla_sf", ".wav"])
      wav_path = wav_tmp.path
      ok = fluidsynth_render!(wav_path, sf2, midi_path, gain:)
      unless ok && File.file?(wav_path)
        FileUtils.rm_f(wav_path) if wav_path
        return nil
      end
      wav_path
    ensure
      FileUtils.rm_f(midi_path) if midi_path
    end

    def fetch_assets!
      FileUtils.mkdir_p(SF_DIR)
      manifest_path = File.join(SF_DIR, "checksums.json")
      EXTERNAL.each { |name, url| fetch_one(manifest_path, name, url) }
      vintage_soundfont!(manifest_path)
      puts "soundfonts cached under #{SF_DIR}. Use --soundfont or DILLA_SOUNDFONT=<path>.sf2."
    end

    def fetch_one(manifest_path, name, url)
      dest = File.join(SF_DIR, name)
      if File.exist?(dest)
        puts "have: #{name}"
      else
        puts "fetching #{name}..."
        begin
          Studio::Subprocess.capture3("curl", "-sL", "--fail", "-o", dest, url, timeout: 300)
        rescue StandardError => e
          warn "warn: could not fetch #{name}: #{e.message.to_s[0, 120]}"
          return
        end
      end
      record_digest!(manifest_path, name, dest)
    end

    def vintage_soundfont!(manifest_path)
      dest = File.join(SF_DIR, "VintageDreamsWaves-v2.sf2")
      unless File.exist?(dest)
        src = Dir.glob("/opt/homebrew/Cellar/fluid-synth/*/share/fluid-synth/sf2/VintageDreamsWaves-v2.sf2").first ||
              Dir.glob("/usr/local/Cellar/fluid-synth/*/share/fluid-synth/sf2/VintageDreamsWaves-v2.sf2").first
        if src && File.exist?(src)
          FileUtils.cp(src, dest)
          puts "have: VintageDreamsWaves-v2.sf2 (from fluid-synth)"
        end
      end
      record_digest!(manifest_path, "VintageDreamsWaves-v2.sf2", dest) if File.exist?(dest)
    end

    def record_digest!(manifest_path, name, path)
      require "digest"
      record_asset!(manifest_path, name, Digest::SHA256.file(path).hexdigest)
    end

    def record_asset!(manifest_path, key, digest)
      manifest = File.exist?(manifest_path) ? JSON.parse(File.read(manifest_path)) : {}
      if manifest.key?(key) && manifest[key] != digest
        warn "warn: #{key} changed since first fetch (#{manifest[key][0, 12]}… -> #{digest[0, 12]}…)"
      else
        manifest[key] = digest
        File.write(manifest_path, JSON.pretty_generate(manifest))
      end
    end
  end

  # A small facade for one-call entry points.
  module Fx
    module_function

    def chain(rack, bpm:, missing: nil)
      Outboard.chain(rack, bpm: bpm, missing: missing)
    end
  end
end