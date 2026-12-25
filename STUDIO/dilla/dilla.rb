#!/usr/bin/env ruby
# frozen_string_literal: true

# dilla — the STUDIO beat engine.
#
# Pure-Ruby synthesis and dependency-free spectral reference analysis. The
# optional reference downloader uses the yt-dlp executable; no Python modules,
# NumPy, SciPy or Demucs runtime is required.
#
# Everything MASTER expects from `STUDIO/dilla/dilla.rb` is answered here:
#   ruby dilla.rb                       melody merge demo (haunted-fridge, 2 bars)
#   ruby dilla.rb --showcase [--no-video] --out X
#                                      the section-aware 24-bar showcase
#   ruby dilla.rb --progression N [--drums ID] [--profile P] [--groove S]
#                      [--bpm X] [--kit K] [--voice V] [--rig R]
#                      [--sonitex P] [--sonitex-instances N] [--vcs X]
#                      [--drum-balance dB] [--chord-balance dB] [--bars N]
#                      [--seed N] [--out X]
#   ruby dilla.rb --list
#   ruby dilla.rb reference <url|file> [--style j_dilla] [--no-stems] [--max-duration S]
#   ruby dilla.rb industrial-techno --out X [--bpm X] [--bars N]
#   ruby dilla.rb output-path dilla-render-directory [ISO8601]
#   ruby dilla.rb output-path reference-root
#   ruby dilla.rb demo-each
#
# Sample flip (operator-supplied, rights-cleared audio only):
#   SAMPLE_LOOP=file SAMPLE_LOOP_VOL=0.42 SAMPLE_LOOP_WEIGHT=0.6 ruby dilla.rb …
#   … --sample-vol 0.42 --sample-weight 0.6 --sample-slices 8

require "json"
require "yaml"
require "fileutils"
require "rbconfig"
require "digest"
require "time"
require "tmpdir"
require "tempfile"
require_relative "../repligen/subprocess"
require_relative "../repligen/api"
require_relative "lib/fx_emulation"
require_relative "lib/melody"
require_relative "lib/sample_ops"
require_relative "lib/analog_synth"

module Dilla
  ENGINE_ROOT = File.expand_path(__dir__)
  DATA_DIR = File.join(ENGINE_ROOT, "data")
  SCRIPT_PATH = File.expand_path(__FILE__)
  VERSION = "4.7.0"
  SAMPLE_RATE = 44_100

  # Authored pieces and restored historic studies, shared with the browser.
  PIECES_JSON = <<~'JSON'.freeze
    {
    "comment":"The pieces both engines play. Run ruby dilla.rb mirror to regenerate the browser copy.",
    "voices":{
    "voyager_bass":{"name":"Voyager · round bass","type":"ladder","layers":[["triangle",1,0.5,0],["sawtooth",1,0.3,-5],["square",0.5,0.24,3]],"drive":1.5,"resonance":1.15,"floor":150,"hold":2.2,"sweep":5,"attack":0.006,"decay":0.2,"sustain":0.72,"release":0.07,"glide":0.045,"sway":2,"swayRate":0.21,"level":0.62},
    "voyager_lead":{"name":"Voyager · singing lead","type":"ladder","layers":[["sawtooth",1,0.4,-6],["triangle",1,0.34,4],["square",0.5,0.14,0]],"drive":1.3,"resonance":1.5,"floor":500,"hold":1.9,"sweep":2.6,"attack":0.02,"decay":0.5,"sustain":0.7,"release":0.28,"glide":0.07,"sway":7,"swayRate":4.9,"level":0.3},
    "virus_lead":{"name":"Virus · liquid lead","type":"ladder","layers":[["sawtooth",1,0.26,-17],["sawtooth",1,0.3,0],["sawtooth",1,0.26,16],["square",2,0.08,5]],"drive":1.8,"resonance":3.2,"floor":420,"hold":1.5,"sweep":4.5,"attack":0.01,"decay":0.34,"sustain":0.6,"release":0.3,"glide":0.11,"sway":16,"swayRate":5.6,"level":0.26},
    "microkorg_pad":{"name":"MicroKorg · warm pad","type":"analog","layers":[["sawtooth",1,0.26,-8],["square",1,0.14,7],["triangle",2,0.08,3]],"attack":0.45,"decay":6,"sustain":0.75,"release":2.2,"resonance":1.1,"brightness":0.16,"sway":4,"swayRate":4.6,"level":0.72},
    "ob6_pad":{"name":"OB-6 · slow swell","type":"analog","layers":[["sawtooth",1,0.3,-11],["sawtooth",1,0.3,10],["square",0.5,0.12,-3]],"attack":0.5,"decay":7,"sustain":0.82,"release":2.6,"resonance":1.9,"swell":true,"brightness":0.24,"level":0.7}
    },
    "pieces":[
    {"id":"bachs-slippers","title":"Evening Canon","harmony":"evening-canon","bpm":66,"swing":52,"drums":"evening_canon","browser_drums":"evening-canon","groove":"dilla_shadow","voices":{"keys":"rhodes_mark1","pads":"microkorg_pad","tune":"voyager_lead","bass":"voyager_bass"},"figure":[0,1,2,3,1,2,3,2],
    "segments":[
    {"symbol":"Ebmaj9","bass":"Eb2","keys":["G3","Bb3","D4","F4"],"pads":["Eb3","G3","D4"],"steps":16},
    {"symbol":"Bb9/D","bass":"D2","keys":["F3","Bb3","C4","F4"],"pads":["D3","F3","C4"],"steps":16},
    {"symbol":"Cm9","bass":"C2","keys":["G3","Bb3","D4","Eb4"],"pads":["C3","G3","D4"],"steps":16},
    {"symbol":"Bbm11","bass":"Bb1","keys":["F3","Ab3","Db4","Eb4"],"pads":["Bb2","F3","Db4"],"steps":16},
    {"symbol":"Abmaj9","bass":"Ab1","keys":["G3","Bb3","C4","Eb4"],"pads":["Ab2","G3","C4"],"steps":16},
    {"symbol":"Gm11","bass":"G1","keys":["F3","Bb3","C4","D4"],"pads":["G2","F3","C4"],"steps":16},
    {"symbol":"Fm9","bass":"F1","keys":["Eb3","G3","Ab3","C4"],"pads":["F2","Eb3","Ab3"],"steps":16},
    {"symbol":"Bb13sus","bass":"Bb1","keys":["Ab3","C4","Eb4","G4"],"pads":["Bb2","Ab3","Eb4"],"steps":16},
    {"symbol":"Ebmaj9/G","bass":"G1","keys":["G3","Bb3","D4","F4"],"pads":["G2","G3","D4"],"steps":16},
    {"symbol":"Abmaj7#11","bass":"Ab1","keys":["G3","C4","D4","G4"],"pads":["Ab2","G3","D4"],"steps":16},
    {"symbol":"Am7b5","bass":"A1","keys":["G3","C4","Eb4","A4"],"pads":["A2","G3","Eb4"],"steps":16},
    {"symbol":"Bbsus9","bass":"Bb1","keys":["F3","Ab3","C4","Eb4"],"pads":["Bb2","F3","C4"],"steps":16},
    {"symbol":"G7b9/B","bass":"B1","keys":["F3","Ab3","D4","G4"],"pads":["B2","F3","D4"],"steps":16},
    {"symbol":"Cm9","bass":"C2","keys":["G3","Bb3","D4","Eb4"],"pads":["C3","G3","D4"],"steps":16},
    {"symbol":"F13","bass":"F1","keys":["G3","A3","D4","Eb4"],"pads":["F2","G3","D4"],"steps":16},
    {"symbol":"Bbsus9","bass":"Bb1","keys":["Ab3","C4","Eb4","F4"],"pads":["Bb2","Ab3","Eb4"],"steps":16}
    ],
    "tune":[[4,"G4",6],[12,"Bb4",4],[16,"D5",10],[28,"C5",4],[32,"Eb5",8],[40,"D5",6],[48,"Db5",12],[68,"C5",6],[76,"Bb4",4],[80,"Bb4",6],[88,"D5",6],[96,"C5",12],[120,"C5",4],[124,"D5",3],[128,"F5",8],[136,"D5",6],[144,"C5",6],[152,"D5",6],[160,"C5",6],[168,"Eb5",6],[176,"F5",8],[184,"Eb5",6],[192,"F5",6],[200,"D5",6],[208,"Eb5",8],[218,"D5",4],[224,"C5",8],[232,"A4",6],[240,"C5",6],[248,"Ab4",6]]},
    {"id":"moon-parking","title":"Splinter Moon","harmony":"catalogue:astral_journey","bpm":82,"swing":54,"drums":"splinter","browser_drums":"splinter","groove":"astral_pocket","voices":{"keys":"rhodes_mark1","pads":"ob6_pad","tune":"voyager_lead","bass":"voyager_bass"},
    "segments":[
    {"symbol":"Dm9","bass":"D2","keys":["C4","E4","F4","A4"],"pads":["D3","A3","C4","E4","F4"],"steps":32},
    {"symbol":"G13sus","bass":"G2","keys":["C4","E4","F4","A4"],"pads":["G3","C4","E4","F4","A4"],"steps":32},
    {"symbol":"Cmaj9","bass":"C2","keys":["D4","E4","G4","B4"],"pads":["C3","G3","B3","D4","E4"],"steps":32},
    {"symbol":"Fmaj9#11","bass":"F2","keys":["B3","E4","G4","A4"],"pads":["F3","A3","C4","E4","B4"],"steps":32},
    {"symbol":"Bm7b5","bass":"B1","keys":["B3","D4","F4","A4"],"pads":["B2","F3","A3","D4"],"steps":32},
    {"symbol":"E7b9","bass":"E2","keys":["B3","D4","F4","Ab4"],"pads":["E3","G#3","D4","F4"],"steps":32},
    {"symbol":"Am9","bass":"A1","keys":["B3","C4","E4","G4"],"pads":["A3","C4","E4","G4","B4"],"steps":32},
    {"symbol":"Abmaj7#11","bass":"Ab1","keys":["C4","D4","Eb4","G4"],"pads":["Ab3","C4","Eb4","G4","D5"],"steps":32},
    {"symbol":"Gm9","bass":"G2","keys":["Bb3","D4","F4","A4"],"pads":["G3","Bb3","D4","F4","A4"],"steps":32},
    {"symbol":"C13","bass":"C2","keys":["Bb3","D4","E4","A4"],"pads":["C3","E3","Bb3","D4","A4"],"steps":32},
    {"symbol":"Fmaj9","bass":"F2","keys":["A3","C4","E4","G4"],"pads":["F3","A3","C4","E4","G4"],"steps":32},
    {"symbol":"Fm9","bass":"F2","keys":["Ab3","C4","Eb4","G4"],"pads":["F3","Ab3","C4","Eb4","G4"],"steps":32},
    {"symbol":"Em7","bass":"E2","keys":["B3","D4","E4","G4"],"pads":["E3","G3","B3","D4"],"steps":32},
    {"symbol":"A7b13","bass":"A1","keys":["Db4","E4","F4","G4"],"pads":["A3","C#4","G4","F5"],"steps":32},
    {"symbol":"Dm9/F","bass":"F2","keys":["C4","E4","F4","A4"],"pads":["D3","F3","A3","C4","E4"],"steps":32},
    {"symbol":"A7sus4","bass":"A1","keys":["B3","D4","E4","G4"],"pads":["A3","D4","E4","G4","B4"],"steps":32}
    ],
    "tune":[[8,"A4",4],[14,"C5",2],[16,"E5",10],[40,"D5",4],[46,"C5",2],[48,"A4",10],[72,"G4",4],[78,"B4",2],[80,"D5",10],[104,"A4",4],[110,"B4",2],[112,"G4",10],[136,"A4",4],[142,"B4",2],[144,"D5",10],[168,"F5",4],[174,"D5",2],[176,"B4",10],[200,"C5",4],[206,"B4",2],[208,"E5",12],[232,"Eb5",4],[238,"D5",2],[240,"C5",10],[264,"Bb4",4],[270,"D5",2],[272,"F5",10],[296,"E5",4],[302,"D5",2],[304,"A4",10],[328,"C5",4],[334,"E5",2],[336,"G5",10],[360,"G5",4],[366,"Eb5",2],[368,"C5",10],[392,"B4",4],[398,"D5",2],[400,"E5",10],[424,"F5",4],[430,"E5",2],[432,"Db5",10],[456,"D5",4],[462,"E5",2],[464,"F5",10],[488,"E5",4],[494,"D5",2],[496,"B4",8]]},
    {"id":"buttered-stairs","title":"Afterglow","harmony":"catalogue:afterglow","bpm":84,"swing":54,"drums":"dilla_broken_full","browser_drums":"broken","groove":"dilla_shadow","voices":{"keys":"rhodes_dusty","pads":"microkorg_pad","tune":"voyager_lead","bass":"voyager_bass"},
    "segments":[
    {"symbol":"Fm9","bass":"F2","keys":["Ab3","C4","Eb4","G4"],"pads":["F3","Ab3","Eb4","G4","C5"],"steps":32},
    {"symbol":"Abmaj9/Eb","bass":"Eb2","keys":["Bb3","C4","Eb4","Ab4"],"pads":["Eb3","G3","C4","Bb4"],"steps":32},
    {"symbol":"Dbmaj9#11","bass":"Db2","keys":["Ab3","C4","F4","G4"],"pads":["Db3","F3","C4","G4","Eb5"],"steps":32},
    {"symbol":"Cm9","bass":"C2","keys":["Bb3","D4","Eb4","G4"],"pads":["C3","G3","Bb3","D4","Eb5"],"steps":32},
    {"symbol":"Bbm9","bass":"Bb1","keys":["C4","Db4","F4","Ab4"],"pads":["Bb3","F4","Ab4","C5"],"steps":32},
    {"symbol":"Eb13","bass":"Eb2","keys":["C4","Db4","F4","G4"],"pads":["Eb3","G3","Db4","C5"],"steps":32},
    {"symbol":"Abmaj9","bass":"Ab1","keys":["Bb3","C4","Eb4","G4"],"pads":["Ab3","C4","G4","Bb4"],"steps":32},
    {"symbol":"C7b9b13","bass":"C2","keys":["Bb3","Db4","E4","Ab4"],"pads":["C3","E3","Bb3","Db4","Ab4"],"steps":32}
    ],
    "tune":[[6,"C5",3],[10,"Eb5",2],[12,"C5",2],[14,"Bb4",2],[16,"G4",10],[38,"C5",3],[42,"Eb5",2],[44,"F5",3],[48,"Eb5",10],[70,"F5",3],[74,"Eb5",2],[76,"C5",2],[78,"Ab4",2],[80,"G4",10],[104,"Bb4",4],[110,"D5",2],[112,"Eb5",8],[134,"Db5",3],[138,"F5",2],[140,"Db5",2],[142,"C5",2],[144,"Ab4",10],[166,"Db5",3],[170,"F5",2],[172,"G5",3],[176,"F5",10],[196,"Eb5",4],[202,"C5",3],[208,"Bb4",10],[230,"Ab4",3],[234,"Bb4",2],[236,"Db5",3],[240,"C5",8]]},
    {"id":"drunk-trolley","title":"Concrete Knock","harmony":"drunk-trolley","bpm":96,"swing":53,"drums":"flylo_knock","browser_drums":"knock","groove":"los_angeles","voices":{"keys":"wurlitzer_200a","pads":"ob6_pad","tune":"virus_lead","bass":"voyager_bass"},
    "segments":[
    {"symbol":"Gbm11","bass":"Gb1","keys":["A3","B3","E4","Ab4"],"pads":["Gb2","A3","Ab4"],"steps":16},
    {"symbol":"Dmaj9#11","bass":"D2","keys":["A3","Db4","E4","Ab4"],"pads":["D3","A3","Ab4"],"steps":16},
    {"symbol":"Bbmaj9","bass":"Bb1","keys":["C4","D4","F4","A4"],"pads":["Bb2","A3","F4"],"steps":16},
    {"symbol":"Gm11","bass":"G1","keys":["Bb3","C4","F4","A4"],"pads":["G2","Bb3","A4"],"steps":16},
    {"symbol":"Ebmaj9#11","bass":"Eb2","keys":["G3","D4","F4","A4"],"pads":["Eb3","G3","F4"],"steps":16},
    {"symbol":"Cm9","bass":"C2","keys":["G3","D4","Eb4","Bb4"],"pads":["C3","Bb3","G4"],"steps":16},
    {"symbol":"Abmaj7#5#9","bass":"Ab1","keys":["G3","C4","E4","B4"],"pads":["Ab2","G3","E4"],"steps":16},
    {"symbol":"Db7#9","bass":"Db2","keys":["F3","B3","E4","Ab4"],"pads":["Db3","F3","E4"],"steps":16}
    ],
    "tune":[[3,"E5",2],[6,"Db5",2],[9,"B4",5],[19,"E5",2],[22,"Db5",2],[25,"Ab4",5],[35,"F5",2],[38,"D5",2],[41,"C5",5],[51,"F5",2],[54,"D5",2],[57,"Bb4",5],[67,"D5",2],[70,"F5",2],[73,"A5",5],[83,"G5",2],[86,"Eb5",2],[89,"D5",5],[99,"E5",2],[102,"C5",2],[105,"B4",5],[115,"E5",2],[118,"Db5",2],[121,"B4",5]]},
    {"id":"choir-on-a-moped","title":"Choir Loft","harmony":"choir-moped","bpm":80,"swing":53,"drums":"in_space","browser_drums":"in-space","groove":"in_space","voices":{"keys":"rhodes_mark1","pads":"microkorg_pad","tune":"voyager_lead","bass":"voyager_bass"},
    "segments":[
    {"symbol":"Abmaj9","bass":"Ab1","keys":["C4","Eb4","G4","Bb4"],"pads":["Ab2","C4","G4"],"steps":16},
    {"symbol":"Cm7","bass":"C2","keys":["Bb3","Eb4","G4","C5"],"pads":["C3","Bb3","G4"],"steps":8},
    {"symbol":"C7b9b13","bass":"C2","keys":["Bb3","E4","Ab4","Db5"],"pads":["C3","Bb3","Ab4"],"steps":8},
    {"symbol":"Fm9","bass":"F1","keys":["Ab3","Eb4","G4","C5"],"pads":["F2","Ab3","G4"],"steps":16},
    {"symbol":"Ebm9","bass":"Eb1","keys":["Gb3","Db4","F4","Bb4"],"pads":["Eb2","Gb3","F4"],"steps":8},
    {"symbol":"Ab13","bass":"Ab1","keys":["Gb3","C4","F4","Bb4"],"pads":["Ab2","Gb3","F4"],"steps":8},
    {"symbol":"Dbmaj9","bass":"Db2","keys":["F3","C4","Eb4","Ab4"],"pads":["Db3","F3","Eb4"],"steps":16},
    {"symbol":"Dbm6","bass":"Db2","keys":["E3","Bb3","Eb4","Ab4"],"pads":["Db3","E3","Eb4"],"steps":16},
    {"symbol":"Abmaj9/Eb","bass":"Eb1","keys":["G3","C4","Eb4","Bb4"],"pads":["Eb2","G3","Eb4"],"steps":8},
    {"symbol":"F7b9","bass":"F1","keys":["A3","Eb4","Gb4","C5"],"pads":["F2","A3","Gb4"],"steps":8},
    {"symbol":"Bbm9","bass":"Bb1","keys":["Ab3","Db4","F4","C5"],"pads":["Bb2","Ab3","F4"],"steps":8},
    {"symbol":"Eb13","bass":"Eb1","keys":["G3","Db4","F4","C5"],"pads":["Eb2","G3","F4"],"steps":8}
    ],
    "tune":[[4,"Eb5",3],[8,"F5",2],[10,"Eb5",2],[12,"C5",4],[16,"Bb4",5],[24,"C5",3],[28,"Db5",3],[32,"C5",6],[40,"Ab4",2],[42,"Bb4",2],[44,"C5",4],[48,"Db5",5],[54,"Bb4",2],[56,"C5",7],[68,"Eb5",3],[72,"F5",2],[74,"Ab5",5],[82,"Ab5",3],[86,"E5",2],[88,"Eb5",7],[98,"Eb5",3],[102,"C5",2],[104,"C5",3],[108,"Eb5",3],[112,"Db5",5],[120,"Db5",3],[124,"C5",3]]}
    ],
    "club_voices":{
    "club_bass":{"type":"ladder","layers":[["triangle",1,0.66,0],["sine",1,0.27,0],["sawtooth",1,0.12,0]],"drive":1.3,"resonance":0.85,"floor":180,"hold":1,"sweep":0,"lift":360,"attack":0.003,"decay":0.075,"sustain":0.46,"release":0.045,"level":0.8},
    "club_stab":{"type":"ladder","layers":[["sawtooth",1,0.52,0],["square",1,0.18,5],["sine",2,0.11,0]],"drive":1.2,"resonance":2.2,"floor":300,"hold":1.7,"sweep":5.3,"lift":1100,"attack":0.003,"decay":0.13,"sustain":0.1,"release":0.09,"level":0.6},
    "club_acid":{"type":"ladder","layers":[["sawtooth",1,0.68,0]],"drive":1.8,"resonance":8.5,"floor":220,"hold":1.6,"sweep":7.4,"lift":1100,"attack":0.002,"decay":0.16,"sustain":0.23,"release":0.065,"glide":0.085,"level":0.5}
    },
    "industrial":{"ghostKick":{"ruby":"ghost_kick","lane":"k","midi":35,"sound":[0.105,0.001,0.62,0],"cycles":[{"period":16,"hits":[[3,0.3],[11,0.3]]}]},"lowTom":{"ruby":"low_tom","lane":"k","midi":45,"sound":[0.16,0.002,0.63,0],"cycles":[{"period":16,"hits":[[7,0.43],[15,0.43]]},{"period":64,"hits":[[53,0.43]]}]},"steelRim":{"ruby":"steel_rim","lane":"h","midi":37,"sound":[0.095,0.001,0.45,-0.22],"cycles":[{"period":3,"phase":1,"hits":[[0,0.36]]}],"downbeat":0.19},"relayHit":{"ruby":"relay_hit","lane":"c","midi":56,"sound":[0.12,0.001,0.42,0.24],"cycles":[{"period":20,"phase":4,"hits":[[5,0.46]]}]},"noiseBlast":{"ruby":"noise_blast","lane":"s","midi":49,"sound":[0.46,0.008,0.38,0.12],"cycles":[{"period":16,"hits":[[8,0.42]]},{"period":32,"hits":[[31,0.26]]}]}},
    "techno":[
    {"id":"haunted-fridge","title":"Haunted Fridge","browser":{"d":"club-hypnotic","b":"club-pedal","k":"club-stabs","p":"club-air"},"bpm":138,"swing":0,"kit":"kit_basement","rig":"club","voice":"club_stab","pad":"juno_106","steps":16,"drums":{"k":[[0,1],[4,1],[8,1],[12,1]],"s":[[4,0.64],[12,0.72]],"c":[[4,0.24],[12,0.32]],"h":[[1,0.32],[3,0.48],[5,0.28],[7,0.42],[9,0.34],[11,0.48],[13,0.3],[15,0.53]],"o":[[2,0.65],[6,0.57],[10,0.65],[14,0.61]]},"bass":[[2,"F2"],[6,"F2"],[10,"F2"],[14,"Eb2"]],"keys":[[2,["F3","Ab3","C4"]],[10,["F3","Ab3","Eb4"]]],"answers":[[15,"C5"],[23,"Ab4"],[29,"F4"]],"pads":[[0,["F3","C4","Eb4"]]],"industrial":{"phase":0,"weight":0.85}},
    {"id":"dentist-at-4-am","title":"Dentist at 4 AM","harmony":"dentist","browser":{"d":"hate-grind","b":"dentist","k":"dentist","p":"dentist"},"bpm":154,"swing":0,"kit":"kit_break","rig":"club","voice":"club_acid","pad":"juno_106","steps":16,"drums":{"k":[[0,1],[3,0.5],[4,1],[7,0.6],[8,1],[11,0.5],[12,1],[15,0.7]],"s":[[4,0.9],[7,0.3],[12,0.9],[15,0.4]],"c":[],"h":[[0,0.9],[1,0.8],[2,0.9],[3,0.7],[4,0.9],[5,0.8],[6,0.9],[7,0.7],[8,0.9],[9,0.8],[10,0.9],[11,0.7],[12,0.9],[13,0.8],[14,0.9],[15,0.7]],"o":[]},"figure":[0,1,0,2,0,3,2,1],"pulse":[2,6,10,14],"segments":[{"symbol":"Fm","bass":"F1","keys":["F3","Ab3","C4","Eb4"],"pads":["F2","F3","C4"],"steps":16},{"symbol":"Fm7","bass":"F1","keys":["F3","Gb3","C4","Db4"],"pads":["F2","F3","C4"],"steps":16},{"symbol":"Dbmaj7","bass":"Db2","keys":["F3","Ab3","Db4","C4"],"pads":["Db3","F3","Db4"],"steps":16},{"symbol":"Gbmaj7","bass":"Gb1","keys":["F3","Gb3","Bb3","Db4"],"pads":["Gb2","F3","Db4"],"steps":16},{"symbol":"Fm7","bass":"F1","keys":["F3","Ab3","Eb4","C4"],"pads":["F2","F3","Eb4"],"steps":16},{"symbol":"Fm7","bass":"F1","keys":["F3","Gb3","Db4","C4"],"pads":["F2","F3","Db4"],"steps":16},{"symbol":"Bbm7","bass":"Bb1","keys":["F3","Ab3","Bb3","Db4"],"pads":["Bb2","F3","Db4"],"steps":16},{"symbol":"C7b9","bass":"C2","keys":["E3","G3","Bb3","Db4"],"pads":["C3","E3","Db4"],"steps":16}],"industrial":{"phase":1,"weight":1}},
    {"id":"submarine-divorce","title":"Submarine Divorce","browser":{"d":"track:sublevel","b":"track:sublevel","k":"track:sublevel","p":"track:sublevel"},"kit":"kit_basement","rig":"club_dub","steps":64,"tag":"Deep dub · D minor","bpm":132,"swing":0,"seed":202612171,"voice":"club_stab","pad":"juno_106","bars":[8,16,24,8,8,24,8],"audio":{"drive":27,"kickTune":42,"kickDecay":34,"rumble":18,"rumbleTune":25,"rumbleDecay":24,"clubCutoff":34,"resonance":40,"delay":30,"dubFeedback":27,"reverb":18,"width":54,"phraseMotion":30,"mutation":0,"duck":36,"comp":22,"performanceDensity":50,"acidAccent":56,"acidSlide":43},"mix":{"drum":76,"bass":57,"keys":52,"pads":12,"master":77},"drums":{"k":[[0,1],[4,1],[8,1],[12,1]],"s":[[4,0.55],[12,0.65]],"c":[[12,0.28]],"h":[[3,0.48],[7,0.57],[11,0.48],[15,0.62]],"o":[[2,0.53],[10,0.52]]},"bass":[[2,"D2"],[10,"D2"],[14,"A2"],[18,"D2"],[26,"D2"],[34,"Bb2"],[42,"Bb2"],[46,"A2"],[50,"D2"],[58,"D2"],[62,"A2"]],"keys":[[3,["F4","A4"]],[11,["E4","A4"]],[19,["F4","A4"]],[35,["D4","F4"]],[51,["F4","A4"]],[59,["E4","A4"]]],"pads":[[16,["A4","C5"]],[48,["A4","D5"]]],"reply":["A4","F4","E4","D4"],"turn":"A2","industrial":{"phase":2,"weight":0.68}},
    {"id":"crying-photocopier","title":"Crying Photocopier","browser":{"d":"track:meridian","b":"track:meridian","k":"track:meridian","p":"track:meridian"},"kit":"kit_break","rig":"club","steps":64,"tag":"Emotive machine soul · G minor","bpm":140,"swing":0,"seed":202612175,"voice":"prophet_5","pad":"tape_strings","bars":[8,16,24,16,8,24,8],"audio":{"drive":38,"kickTune":53,"kickDecay":32,"rumble":20,"rumbleTune":80,"rumbleDecay":24,"clubCutoff":45,"resonance":55,"delay":17,"dubFeedback":15,"reverb":18,"width":54,"phraseMotion":30,"mutation":0,"duck":36,"comp":22,"performanceDensity":50,"acidAccent":56,"acidSlide":43},"mix":{"drum":76,"bass":57,"keys":52,"pads":12,"master":77},"drums":{"k":[[0,1],[4,1],[8,1],[12,1]],"s":[[4,0.55],[12,0.65]],"c":[[12,0.28]],"h":[[3,0.47],[7,0.55],[11,0.5],[15,0.59]],"o":[[2,0.55],[6,0.43],[10,0.51],[14,0.58]]},"bass":[[2,"G2"],[10,"G2"],[18,"Eb2"],[26,"Eb2"],[34,"Bb2"],[42,"Bb2"],[50,"F2"],[58,"F2"]],"keys":[[3,["Bb4","D5"]],[11,["A4"]],[19,["G4","Bb4"]],[27,["F4"]],[35,["A4","D5"]],[43,["C5"]],[51,["A4","C5"]],[59,["G4"]]],"pads":[[16,["Bb4","D5"]],[32,["F4","A4"]],[48,["A4","C5"]]],"reply":["D5","C5","Bb4","G4"],"turn":"D3","industrial":{"phase":0,"weight":0.76}},
    {"id":"angry-toaster","title":"Angry Toaster","browser":{"d":"track:black-current","b":"track:black-current","k":"track:black-current","p":"track:black-current"},"kit":"kit_break","rig":"club","steps":64,"tag":"Acid hypnosis · F minor","bpm":146,"swing":0,"seed":202612176,"voice":"club_acid","pad":"juno_106","bars":[8,16,24,8,8,32,8],"audio":{"drive":46,"kickTune":50,"kickDecay":34,"rumble":20,"rumbleTune":50,"rumbleDecay":24,"clubCutoff":39,"resonance":58,"delay":12,"dubFeedback":14,"reverb":10,"width":54,"phraseMotion":30,"mutation":0,"acidAccent":56,"acidSlide":43,"duck":36,"comp":22,"performanceDensity":50},"mix":{"drum":76,"bass":57,"keys":52,"pads":12,"master":77},"drums":{"k":[[0,1],[4,1],[8,1],[12,1]],"s":[[4,0.55],[12,0.65]],"c":[[12,0.28]],"h":[[1,0.37],[3,0.51],[7,0.57],[11,0.54],[15,0.6]],"o":[[2,0.56],[6,0.49],[10,0.56],[14,0.48]]},"bass":[[2,"F2"],[10,"F2"],[18,"F2"],[26,"F2"],[34,"Db2"],[42,"Db2"],[50,"F2"],[58,"F2"]],"keys":[[1,["F3"]],[5,["Ab3"]],[7,["C4"]],[13,["Eb4"]],[17,["F3"]],[21,["Ab3"]],[23,["C4"]],[29,["G4"]],[33,["Db4"]],[37,["Ab3"]],[39,["C4"]],[45,["Db4"]],[49,["F3"]],[53,["Ab3"]],[55,["C4"]],[61,["Eb4"]]],"pads":[[32,["Ab4","Eb5"]],[48,["C4","F4"]]],"reply":["C4","Eb4","Ab4","F4"],"turn":"C3","industrial":{"phase":1,"weight":0.92}}
    ]
    }
  JSON
  RESTORED_JSON = <<~'JSON'.freeze
    {"opening":{"title":"Pressure Print","tag":"Dub techno","browser":{"d":"track:pressure-print","b":"track:pressure-print","k":"track:pressure-print","p":"track:pressure-print"},"bpm":128,"swing":0,"seed":1349675374,"steps":64,"bars":[4,8,12,8,8,16,8],"voice":"rose_brass","pad":"pearl_chorus","reply":["F4","Ab4","C5","G4"],"audio":{"drive":33,"kickTune":38,"kickDecay":30,"rumble":16,"duck":48,"clubCutoff":47,"resonance":49,"delay":58,"dubFeedback":57,"reverb":40,"width":62,"phraseMotion":48,"mutation":0,"performanceDensity":50},"mix":{"drum":76,"bass":53,"keys":54,"pads":25,"master":74},
    "drums":{"k":[[0,1],[4,0.93],[8,0.96],[12,0.94]],"s":[[12,0.5]],"c":[[4,0.52],[12,0.62]],"h":[[1,0.28],[3,0.49],[7,0.22],[9,0.3],[11,0.45],[15,0.43]],"o":[[2,0.37],[6,0.43],[10,0.52],[14,0.4]]},"bass":[[2,"F2"],[10,"C3"],[14,"F2"],[18,"F2"],[23,"Ab2"],[30,"F2"],[34,"Db2"],[42,"Ab2"],[46,"C3"],[50,"Eb2"],[55,"Bb2"],[62,"Gb2"]],"keys":[[1,["Ab3","C4","G4"]],[10,["Eb4","G4"]],[21,["Ab3","C4","Eb4"]],[29,["C4","G4"]],[35,["Ab3","C4","F4"]],[43,["C4","F4","Ab4"]],[53,["Bb3","Db4","F4"]],[61,["Db4","Gb4"]]],"pads":[[0,["C4","Eb4","G4"]],[32,["Ab3","C4","F4"]],[48,["Bb3","Db4","F4"]]],"id":"pressure-print","kit":"kit_basement","rig":"club_dub","industrial":{"phase":0,"weight":0}},
    "harmony":[{"id":"dilla_life","title":"J Dilla 'Life' Progression","bpm":90,"fx":"dilla_butter","voice":"rhodes_dusty","segments":[{"symbol":"Bbm9","bass":"Bb1","keys":["Bb2","F3","A3","C4","E4"],"pads":["Bb2","F3","A3","C4","E4"],"steps":12},{"symbol":"C7","bass":"C2","keys":["C3","E3","G3","Bb3","D4"],"pads":["C3","E3","G3","Bb3","D4"],"steps":12},{"symbol":"Fm9","bass":"F2","keys":["F3","Ab3","C4","Eb4","G4"],"pads":["F3","Ab3","C4","Eb4","G4"],"steps":12},{"symbol":"Bbm9","bass":"Bb1","keys":["Bb2","F3","A3","C4","E4"],"pads":["Bb2","F3","A3","C4","E4"],"steps":12}]},{"id":"dilla_dreamscape","title":"Dilla Dreamscape","bpm":85,"fx":"lofi_dream","voice":"rhodes_dusty","segments":[{"symbol":"Ebmaj9","bass":"Eb2","keys":["Eb3","G3","Bb3","D4","F#4"],"pads":["Eb3","G3","Bb3","D4","F#4"],"steps":14},{"symbol":"Cm9","bass":"C2","keys":["C3","Eb3","G3","Bb3","D4"],"pads":["C3","Eb3","G3","Bb3","D4"],"steps":14},{"symbol":"Abmaj13","bass":"Ab2","keys":["Ab3","C4","Eb4","Ab4","C5"],"pads":["Ab3","C4","Eb4","Ab4","C5"],"steps":14},{"symbol":"Bb13sus","bass":"Bb2","keys":["Bb3","Eb4","F4","Bb4","D5"],"pads":["Bb3","Eb4","F4","Bb4","D5"],"steps":14}]},{"id":"soulquarians_butter","title":"Soulquarians Butter","bpm":96,"fx":"dilla_butter","voice":"rhodes_dusty","segments":[{"symbol":"Fmaj9","bass":"F2","keys":["F3","A3","C4","E4","A4"],"pads":["F3","A3","C4","E4","A4"],"steps":13},{"symbol":"Dm11","bass":"D2","keys":["D3","A3","D4","F4","A4"],"pads":["D3","A3","D4","F4","A4"],"steps":13},{"symbol":"Bbmaj13","bass":"Bb2","keys":["Bb3","D4","F4","Bb4","D5"],"pads":["Bb3","D4","F4","Bb4","D5"],"steps":13},{"symbol":"C13","bass":"C2","keys":["C3","E3","G3","B3","E4"],"pads":["C3","E3","G3","B3","E4"],"steps":13}]},{"id":"slum_village","title":"Slum Village Glow","bpm":98,"fx":"warm_tape","voice":"rhodes_dusty","segments":[{"symbol":"Gmaj9","bass":"G2","keys":["G3","B3","D4","F#4","B4"],"pads":["G3","B3","D4","F#4","B4"],"steps":13},{"symbol":"Em11","bass":"E2","keys":["E3","B3","E4","G4","B4"],"pads":["E3","B3","E4","G4","B4"],"steps":13},{"symbol":"Cmaj13","bass":"C2","keys":["C3","E3","G3","C4","F4"],"pads":["C3","E3","G3","C4","F4"],"steps":13},{"symbol":"D13sus","bass":"D2","keys":["D3","G3","A3","D4","F#4"],"pads":["D3","G3","A3","D4","F#4"],"steps":13}]},{"id":"organic_dilla","title":"Organic Dilla (Randomized Per Render)","bpm":90,"fx":"dilla_magic_organic","voice":"rhodes_mark1","organic":true,"segments":[{"symbol":"Cm7","bass":"C2","keys":["C3","Eb3","G3","Bb3"],"pads":["C3","Eb3","G3","Bb3"],"steps":12},{"symbol":"F7","bass":"F1","keys":["F2","Ab2","C3","Eb3","G3"],"pads":["F2","Ab2","C3","Eb3","G3"],"steps":12},{"symbol":"Bbmaj7","bass":"Bb1","keys":["Bb2","D3","F3","A3"],"pads":["Bb2","D3","F3","A3"],"steps":12},{"symbol":"Gm7","bass":"G1","keys":["G2","Bb2","D3","F3"],"pads":["G2","Bb2","D3","F3"],"steps":12}]},{"id":"flylo_space","title":"Flying Lotus Cosmic","bpm":140,"fx":"flylo_cosmic","voice":"fm_glass","segments":[{"symbol":"C#m11","bass":"C#2","keys":["C#3","E3","Ab3","B3","Eb4"],"pads":["C#3","E3","Ab3","B3","Eb4"],"steps":17},{"symbol":"F#7#9","bass":"F#1","keys":["F#2","Bb2","C#3","F3","A3"],"pads":["F#2","Bb2","C#3","F3","A3"],"steps":17},{"symbol":"Amaj9","bass":"A1","keys":["A2","C#3","E3","Ab3","C#4"],"pads":["A2","C#3","E3","Ab3","C#4"],"steps":17},{"symbol":"E7sus4","bass":"E1","keys":["E2","B2","E3","Ab3"],"pads":["E2","B2","E3","Ab3"],"steps":17}]},{"id":"industrial_techno_dilla","title":"Industrial Techno x Dilla Soul","bpm":130,"fx":"sp1200_authentic","voice":"pearl_chorus","segments":[{"symbol":"Am9","bass":"A1","keys":["A2","C3","E3","G3","B3"],"pads":["A2","C3","E3","G3","B3"],"steps":13},{"symbol":"Dm7b5","bass":"D1","keys":["D2","F2","Ab2","C3"],"pads":["D2","F2","Ab2","C3"],"steps":13},{"symbol":"Em7","bass":"E1","keys":["E2","G2","B2","D3"],"pads":["E2","G2","B2","D3"],"steps":13},{"symbol":"Fmaj7#11","bass":"F1","keys":["F2","A2","C#3","E3","A3"],"pads":["F2","A2","C#3","E3","A3"],"steps":13}]},{"id":"flylo_ethereal","title":"Flying Lotus Ethereal Voicings","bpm":85,"fx":"dilla_butter","voice":"fm_glass","segments":[{"symbol":"Ebmaj9","bass":"Eb2","keys":["Eb3","G3","Bb3","D4","F4"],"pads":["Eb3","G3","Bb3","D4","F4"],"steps":14},{"symbol":"Cm9","bass":"C2","keys":["C3","E3","G3"],"pads":["C3","E3","G3"],"steps":14},{"symbol":"Abmaj13","bass":"Ab2","keys":["Ab3","C4","Eb4","G4","Bb4","F5"],"pads":["Ab3","C4","Eb4","G4","Bb4","F5"],"steps":14},{"symbol":"Bb13sus","bass":"Bb2","keys":["Bb3","D4","F4"],"pads":["Bb3","D4","F4"],"steps":14}]}],
    "drums":{"dilla_classic":{"k":[[0,0.9],[6,0.7],[12,0.85]],"s":[[4,1],[12,0.95]],"h":[[0,0.6],[2,0.4],[4,0.65],[6,0.5],[8,0.6],[10,0.4],[12,0.7],[14,0.5]],"o":[[7,0.8],[15,0.75]]},"flylo_broken":{"k":[[0,1],[5,0.6],[10,0.8],[14,0.7]],"s":[[4,0.95],[11,0.9]],"h":[[0,0.5],[1,0.3],[3,0.6],[5,0.4],[7,0.5],[9,0.3],[11,0.7],[13,0.4],[15,0.5]],"c":[[8,0.6]]},"dilla_shadow_full":{"k":[[0,1],[6,0.82],[10,0.9],[13,0.4]],"s":[[4,0.98],[7,0.26],[9,0.24],[12,1],[15,0.22]],"c":[[4,0.3],[12,0.34]],"h":[[0,0.58],[2,0.46],[4,0.58],[6,0.46],[7,0.32],[8,0.62],[10,0.46],[12,0.56],[14,0.46],[15,0.3]],"o":[[7,0.42],[14,0.3]]},"flylo_knock":{"k":[[0,1],[3,0.75],[10,0.95],[13,0.7]],"s":[[4,0.9],[5,0.3],[7,0.35],[11,0.42],[12,0.78],[14,0.6],[15,0.3]],"c":[[1,0.45],[4,0.3],[9,0.4],[11,0.5],[12,0.22],[14,0.16]],"h":[[0,0.9],[2,0.72],[4,0.76],[6,0.7],[8,0.9],[10,0.6],[12,0.8],[14,0.6]],"o":[[6,0.5]]}},
    "prints":{"dilla_butter":{"drumRecording":5,"tape":62,"console":65,"reverb":39,"delay":24,"vinyl":20},"warm_tape":{"drumRecording":2,"tape":68,"wobble":28,"reverb":33},"lofi_dream":{"drumRecording":9,"tape":64,"sampler":52,"reverb":53,"delay":35},"dilla_magic_organic":{"drumRecording":6,"tape":67,"phase":55,"motion":63,"wobble":36,"labChaos":12},"flylo_cosmic":{"drumRecording":6,"tape":57,"phase":62,"motion":61,"reverb":58,"delay":46},"sp1200_authentic":{"drumRecording":4,"tape":54,"sampler":70,"drumSonitex":72,"reverb":37},"dilla_night":{"drumRecording":5,"tape":57,"drumSonitex":46,"duck":14,"delay":32,"dubFeedback":34,"reverb":44,"vinyl":24,"crackle":13,"wobble":26},"dub_stairs":{"drumRecording":6,"tape":64,"drumSonitex":62,"duck":18,"delay":53,"dubFeedback":48,"reverb":58,"vinyl":27,"crackle":19,"wobble":33}}}
  JSON

  module_function

  # loading

  # Write beside the destination and rename only after the complete contents
  # have reached disk. A render may replace its previous take, but readers never
  # see a half-written WAV or sidecar when a process is interrupted.
  def atomic_write(path, contents, binary: false)
    destination = File.expand_path(path)
    directory = File.dirname(destination)
    existing = begin
      File.lstat(destination)
    rescue Errno::ENOENT
      nil
    end
    if existing && (!existing.file? || existing.symlink?)
      raise ArgumentError, "refusing to replace non-regular output: #{destination}"
    end

    mode = existing ? existing.mode & 0o777 : (0o666 & ~File.umask)
    Tempfile.create([".#{File.basename(destination)}.", ".tmp"], directory) do |file|
      file.binmode if binary
      file.write(contents)
      file.flush
      file.fsync
      file.chmod(mode)
      File.rename(file.path, destination)
    end
    path
  end

  def load_json(name)
    path = File.join(DATA_DIR, name)
    JSON.parse(File.read(path))
  rescue Errno::ENOENT, JSON::ParserError => e
    abort "dilla: cannot read #{path}: #{e.message}"
  end

  def catalogue
    @catalogue ||= begin
      data = load_json("dilla.json")
      extra = grooves.fetch("profiles", {})
      # Existing catalogue pockets win; music.yml adds the shared v4.7
      # pockets without silently rewriting a measured profile.
      data["groove_profiles"] = extra.merge(data.fetch("groove_profiles", {}))
      grooves.fetch("aliases", {}).each do |name, target|
        data["groove_profiles"][name] ||= data["groove_profiles"][target]
      end
      data
    end
  end

  # Groove pockets, the showcase, melody profiles and two reference-track
  # measurements share one file; the three JSON files below stay JSON.
  def music
    @music ||= YAML.safe_load_file(File.join(DATA_DIR, "music.yml"), aliases: true)
  rescue Errno::ENOENT, Psych::Exception => e
    abort "dilla: cannot read data/music.yml: #{e.message}"
  end

  def grooves
    @grooves ||= music.fetch("grooves")
  end

  def theory
    @theory ||= load_json("music_theory.json")
  end

  def recovered
    @recovered ||= load_json("recovered_music.json")
  end

  # The pieces dilla.html also plays: same chords, tune, drums and synth designs.
  def mirror_data
    @mirror_data ||= JSON.parse(PIECES_JSON)
  end

  def restored_data
    @restored_data ||= JSON.parse(RESTORED_JSON)
  end

  def industrial_voices
    @industrial_voices ||= mirror_data.fetch("industrial").values.to_h { |spec| [spec.fetch("ruby").to_sym, spec] }.freeze
  end

  def voices
    @voices ||= catalogue.fetch("voices").merge(mirror_data.fetch("voices"), mirror_data.fetch("club_voices"),
      "rose_brass" => { "type" => "prophet", "attack" => 0.09, "brightness" => 0.34, "decay" => 5.0 },
      "pearl_chorus" => { "type" => "juno", "attack" => 0.24, "brightness" => 0.46, "decay" => 7.0 },
      "archive_dark_pad" => { "type" => "analog", "layers" => [["sawtooth", 1.0, 0.48, 0.0], ["sawtooth", 1.0, 0.38, 15.68]],
                              "attack" => 3.0, "decay" => 4.0, "release" => 4.0, "cutoff" => 600.0,
                              "resonance" => 0.65, "brightness" => 0.18, "sustain" => 0.82, "level" => 0.62 })
  end

  def piece_progressions
    mirror_data.fetch("pieces").map do |piece|
      steps = piece.fetch("segments").map { |segment| segment.fetch("steps") }
      bars = steps.sum / 16
      piece.merge("source" => "piece", "chords" => piece.fetch("segments").map { |segment| segment.fetch("symbol") },
                  "chord_bars" => steps.map { |count| count / 16.0 }, "loop_bars" => bars, "bars" => bars,
                  "feel" => { "swing" => piece.fetch("swing") })
    end
  end

  TECHNO_LANES = { "k" => "kick", "s" => "snare", "c" => "soulclap", "h" => "hats", "o" => "open_hat" }.freeze

  def techno_progressions
    [ *mirror_data.fetch("techno"), restored_data.fetch("opening") ].map do |piece|
      steps = piece["segments"] ? piece["segments"].sum { |segment| segment.fetch("steps") } : [piece.fetch("steps"), 32].max
      drums = piece.fetch("drums").to_h { |lane, hits| [TECHNO_LANES.fetch(lane), hits] }
      carried = {}
      %w[kit rig voice pad].each { |key| carried[key] = piece[key] if piece[key] }
      piece.merge(carried, "source" => "techno", "chords" => techno_symbols(piece), "loop_bars" => steps / 16,
                  "bars" => piece["id"] == "pressure-print" ? piece.fetch("bars").sum : steps / 16,
                  "score_bars" => piece["bars"], "drum_grid" => drums, "groove" => "on_grid",
                  "audio" => piece["audio"], "mix" => piece["mix"],
                  "voices" => { "keys" => piece.fetch("voice"), "pads" => piece.fetch("pad"), "bass" => "club_bass" },
                  "feel" => { "swing" => 50.0 })
    end
  end

  def melody_profiles
    @melody_profiles ||= music.fetch("melody_profiles", {}).fetch("profiles", {})
  end

  def melody_profile(name = "dilla")
    Dilla::Melody.parse(melody_profiles[name] || melody_profiles["dilla"] || {})
  end

  # Pub3 keeps the actual stored voicings and the original tempos. Exposing
  # these does not replace either of the established sample-backed styles.
  def archive_progressions
    restored_data.fetch("harmony").map do |row|
      lotus = row.fetch("id").start_with?("flylo")
      archive_progression(row, lotus ? "flylo_broken" : "dilla_classic", row.fetch("id"))
    end + [
      archive_progression(restored_data.fetch("harmony").find { |row| row["id"] == "dilla_life" },
                          "dilla_classic", "dilla_classic", "J Dilla Classic Boom-Bap"),
      archive_progression(restored_data.fetch("harmony").find { |row| row["id"] == "flylo_ethereal" },
                          "flylo_broken", "flylo_broken", "Flying Lotus Broken Beat")
    ]
  end

  def archive_progression(row, drum_id, id, title = row.fetch("title"))
    sections = row.fetch("segments")
    drum_grid = restored_data.fetch("drums").fetch(drum_id).to_h { |lane, hits| [TECHNO_LANES.fetch(lane), hits] }
    pad = %w[flylo_cosmic lofi_dream warm_tape].include?(row.fetch("fx")) || drum_id == "flylo_broken" ? "pearl_chorus" : "archive_dark_pad"
    row.merge("id" => "archive-#{id}", "title" => title, "source" => "archive", "bars" => 48,
              "loop_bars" => (sections.sum { |part| part.fetch("steps") } / 16.0).ceil,
              "chords" => sections.map { |part| part.fetch("symbol") },
              "chord_bars" => sections.map { |part| part.fetch("steps") / 16.0 }, "tune" => [],
              "drum_grid" => drum_grid, "voices" => { "keys" => row.fetch("voice"), "pads" => pad, "bass" => "voyager_bass" },
              "feel" => { "swing" => drum_id == "flylo_broken" ? 62.0 : 58.0 })
  end

  # A one-pedal track has no chord names; its key names the single harmony.
  def techno_symbols(piece)
    return piece["segments"].map { |segment| segment.fetch("symbol") } if piece["segments"]

    ["#{piece.fetch('bass').first.last.delete('0-9')}m7"]
  end

  # Both sets of shared scores are embedded so dilla.html works without sidecars.
  def mirrored_page(page)
    data = mirror_data.slice("voices", "industrial", "pieces", "techno")
    lists = %w[pieces techno].map { |name| "\"#{name}\":[\n#{data.fetch(name).map { |piece| JSON.generate(piece) }.join(",\n")}\n]" }
    block = "const MIRROR={\"voices\":#{JSON.generate(data.fetch('voices'))},\"industrial\":#{JSON.generate(data.fetch('industrial'))},#{lists.join(',')}};\n"
    page.sub(%r{(// pieces:begin[^\n]*\n).*?(?=// pieces:end)}m) { "#{Regexp.last_match(1)}#{block}" }
        .sub(%r{(// restored:begin[^\n]*\n).*?(?=// restored:end)}m) do
      "#{Regexp.last_match(1)}const RESTORED_SCORE=#{JSON.generate(restored_data)};\n"
    end
  end

  def mirror_page
    path = File.join(ENGINE_ROOT, "dilla.html")
    atomic_write(path, mirrored_page(File.read(path)))
    puts "dilla: shared scores -> #{path}"
  end

  def showcase_data
    @showcase_data ||= music.fetch("showcase")
  end

  # Artist-sourced recordings lead the menu. Engine studies, authored theory
  # progressions and lower-confidence recovered notes remain separate tiers.
  # Aliases are deliberately deduplicated in recovered_music.json.
  def progressions
    @progressions ||= begin
      verified = Array(recovered["artist_verified_progressions"]).map { |p| p.merge("source" => "artist_verified") }
      charts = Array(recovered["chart_references"]).map { |p| p.merge("source" => "chart_reference") }
      studies = Array(recovered["engine_modules"]).map { |p| p.merge("source" => "engine_study") }
      verified_ids = verified.map { |p| p["id"] }
      base = catalogue.fetch("progressions").map { |p| p.merge("source" => "engine") }
      rec = recovered.fetch("progressions").reject { |p| verified_ids.include?(p["id"]) }
                    .map { |p| p.merge("source" => "recovered") }
      verified.concat(charts).concat(studies).concat(base).concat(rec).concat(piece_progressions).concat(techno_progressions).concat(archive_progressions)
    end
  end

  def progression_by_ref(ref)
    list = progressions
    return list.fetch(Integer(ref) - 1) if ref.match?(/\A\d+\z/) && Integer(ref).between?(1, list.length)

    list.find { |p| p["id"] == ref } or abort "dilla: no progression named #{ref.inspect}"
  end

  # CLI

  class Options
    attr_accessor :mode, :source, :out, :progression, :drums, :profile, :groove, :bpm,
                  :kit, :voice, :rig, :sonitex, :sonitex_instances, :vcs, :drum_balance,
                  :chord_balance, :bars, :seed, :performer, :style, :piece, :no_stems, :max_duration,
                  :video, :mp3, :midi, :midi_out, :foley, :sample_vol, :sample_weight, :form,
                  :sample_slices, :sample_loop, :sample_motif, :extra, :output_at, :overwrite

    def initialize
      @mode = :render
      @sonitex_instances = 1
      @video = false
      @mp3 = false
      @midi = false
      @foley = false
      @no_stems = false
      @style = "j_dilla"
      @extra = {}
    end
  end

  def parse_cli(argv)
    opts = Options.new
    args = argv.dup
    apply_positional(opts, args)
    parse_flags(opts, args)
    apply_plain_default(opts)
    opts
  end

  # Flag-only invocations (e.g. `--overwrite`) must still render the default
  # melody merge demo instead of silently falling through to the showcase.
  # Any explicit musical target keeps its own rendering path.
  def apply_plain_default(opts)
    return unless opts.mode == :render
    return if opts.progression || opts.bars || opts.seed || opts.out ||
              opts.voice || opts.kit || opts.rig || opts.drums || opts.profile ||
              opts.bpm || opts.groove || opts.piece || opts.form || opts.performer ||
              opts.sonitex || opts.style != "j_dilla"
    apply_melody_demo_defaults(opts)
  end

  # Positional modes first: they read like commands, not flags.
  def apply_positional(opts, args)
    return if apply_subcommand(opts, args)

    apply_query(opts, args)
  end

  def apply_subcommand(opts, args)
    case args.first
    when "reference" then apply_source(opts, args, :reference, "dilla reference: provide a YouTube URL or local audio file")
    when "audition" then apply_source(opts, args, :audition, "audition: provide a progression ID")
    when "fx" then fx_command(opts, args)
    when "measure" then measure_command(opts, args)
    when "sample" then sample_command(opts, args)
    when "fx-selftest" then apply_fx_selftest(opts, args)
    when "concrete" then apply_mode(opts, args, :concrete)
    when "industrial-techno" then apply_mode(opts, args, :industrial_techno)
    when "audit" then apply_source(opts, args, :audit, "audit: provide the rendered WAV path")
    when "battle" then apply_paths(opts, args, :battle)
    when "compare" then apply_paths(opts, args, :compare)
    end
  end

  def apply_source(opts, args, mode, message)
    opts.mode = mode
    args.shift
    opts.source = args.shift or abort message
  end

  def apply_mode(opts, args, mode)
    opts.mode = mode
    args.shift
  end

  def apply_paths(opts, args, mode)
    opts.mode = mode
    args.shift
    opts.extra["paths"] = args.dup
    args.clear
  end

  def apply_query(opts, args)
    first = args.first
    case first
    when "review" then apply_source(opts, args, :review, "review: provide a rendered WAV")
    when "reproduce" then apply_source(opts, args, :reproduce, "reproduce: provide the original .provenance.json path")
    when "output-path" then output_path_query(opts, args)
    when "mirror" then apply_mode(opts, args, :mirror)
    when "demo-each" then apply_mode(opts, args, :demo_each)
    when "--help", "-h", nil
      if first == "--help" || first == "-h"
        opts.mode = :help
      else
        apply_melody_demo_defaults(opts)
      end
      args.shift if first
    end
  end

  # Bare `ruby dilla.rb` now renders the melody merge demo provenance
  # (haunted-fridge, club_stab voice, kit_basement, club rig, 2 bars) as
  # the default instead of the showcase.
  def apply_melody_demo_defaults(opts)
    opts.mode = :render
    opts.style = "j_dilla"
    opts.progression = "haunted-fridge"
    opts.voice = "club_stab"
    opts.kit = "kit_basement"
    opts.rig = "club"
    opts.bars = "2"
    opts.seed = 336171681
    opts.out = "dilla_melody_demo"
  end

  def output_path_query(opts, args)
    opts.mode = :output_path
    args.shift
    opts.source = args.shift or abort "output-path: name dilla-render-directory or reference-root"
    # MASTER's contract appends the query time after the kind
    # (Contracts::Studio.output_path). Thread it into the path
    # authority, which scopes the default render root one folder per UTC
    # day -- the date the output-path contract test pins. The timestamp
    # stays optional: a bare query keeps the flat default directory.
    if args.first.to_s.match?(/\A\d{4}-\d{2}-\d{2}T/)
      opts.output_at = Time.iso8601(args.shift)
    end
  end

  def fx_command(opts, args)
    opts.mode = :fx
    args.shift
    input = args.shift or abort "fx: input WAV path"
    output = nil
    if args.first && !args.first.start_with?("--")
      output = args.shift
    end
    until args.empty?
      flag = args.shift
      case flag
      when "--out" then output = args.shift or abort "fx: --out needs a path"
      when "--rack" then opts.extra["rack"] = args.shift or abort "fx: --rack needs a name"
      when "--bpm" then opts.extra["bpm"] = args.shift or abort "fx: --bpm needs a value"
      else abort "fx: unknown argument #{flag.inspect}"
      end
    end
    opts.source = input
    opts.extra["output"] = output || input.sub(/\.wav\z/i, ".fx.wav")
  end

  def measure_command(opts, args)
    opts.mode = :measure
    args.shift
    paths = args.dup
    abort "measure: provide one or two WAV paths" if paths.empty?
    opts.extra["paths"] = paths
    args.clear
  end

  def sample_command(opts, args)
    opts.mode = :sample
    args.shift
    action = args.shift or abort "sample: action crop|loop|demux"
    spec = { "action" => action }
    case action
    when "crop" then sample_crop_spec(spec, args)
    when "loop" then sample_loop_spec(spec, args)
    when "demux" then sample_demux_spec(spec, args)
    else abort "sample: unknown action #{action.inspect}"
    end
    opts.extra["sample"] = spec
    args.clear
  end

  def sample_crop_spec(spec, args)
    spec["input"] = args.shift or abort "sample crop: input WAV"
    spec["output"] = args.shift or abort "sample crop: output WAV"
    spec["start"] = args.shift or abort "sample crop: start seconds"
    spec["length"] = args.shift
  end

  def sample_loop_spec(spec, args)
    spec["input"] = args.shift or abort "sample loop: input WAV"
    spec["output"] = args.shift or abort "sample loop: output WAV"
    until args.empty?
      flag = args.shift
      case flag
      when "--bars" then spec["bars"] = args.shift or abort "sample loop: --bars needs a value"
      when "--bpm" then spec["bpm"] = args.shift or abort "sample loop: --bpm needs a value"
      when "--crossfade-ms" then spec["crossfade_ms"] = args.shift or abort "sample loop: --crossfade-ms needs a value"
      else abort "sample loop: unknown argument #{flag.inspect}"
      end
    end
  end

  def sample_demux_spec(spec, args)
    spec["input"] = args.shift or abort "sample demux: input audio"
    spec["output"] = args.shift or abort "sample demux: output directory"
    until args.empty?
      flag = args.shift
      case flag
      when "--stems" then spec["two_stems"] = args.shift or abort "sample demux: --stems needs a value"
      when "--model" then spec["model"] = args.shift or abort "sample demux: --model needs a value"
      when "--shifts" then spec["shifts"] = args.shift.to_i
      when "--overlap" then spec["overlap"] = args.shift.to_f
      when "--float32" then spec["float32"] = true
      else abort "sample demux: unknown argument #{flag.inspect}"
      end
    end
  end

  def apply_fx_selftest(opts, args)
    args.shift
    opts.mode = :fx_selftest
    true
  end

  def apply_fx(opts)
    input = File.expand_path(opts.source.to_s)
    output = File.expand_path(opts.extra.fetch("output"))
    abort "fx: input not found or unsafe: #{input}" unless File.file?(input) && !File.symlink?(input)
    ffmpeg = which("ffmpeg") or abort "dilla fx: ffmpeg is required"
    rack = opts.extra.fetch("rack", "donuts")
    bpm = (opts.extra["bpm"] || opts.bpm || 90).to_f
    chain = Dilla::Fx.chain(rack, bpm: bpm)
    _out, err, status = Studio::Subprocess.capture3(ffmpeg, "-hide_banner", "-loglevel", "error", "-y",
                                                    "-i", input, "-af", chain, output, timeout: 600)
    abort "dilla fx: #{err.lines.last.to_s.strip}" unless status.success?
    { "input" => input, "output" => output, "rack" => rack, "bpm" => bpm,
      "filter" => chain, "sha256" => Digest::SHA256.file(output).hexdigest,
      "bytes" => File.size(output) }
  end

  def measure_paths(opts)
    paths = opts.extra.fetch("paths").map { |path| File.expand_path(path) }
    missing = paths.reject { |path| File.file?(path) }
    abort "measure: no such file #{missing.first}" unless missing.empty?
    if paths.length == 1
      { "path" => paths.first, "metrics" => Dilla::MixScore.measure(paths.first) }
    else
      left = Dilla::MixScore.measure(paths[0])
      right = Dilla::MixScore.measure(paths[1])
      { "a" => paths[0], "b" => paths[1], "a_metrics" => left, "b_metrics" => right,
        "delta" => left.keys.to_h { |key| [key, (right[key] || 0.0) - (left[key] || 0.0)] } }
    end
  end

  def apply_sample(opts)
    spec = opts.extra.fetch("sample")
    case spec["action"]
    when "crop"
      dest = Dilla::SampleOps.crop(File.expand_path(spec["input"]), File.expand_path(spec["output"]),
                                   spec["start"].to_f, spec["length"]&.to_f)
      { "action" => "crop", "output" => dest, "bytes" => File.size(dest) }
    when "loop"
      dest, info = Dilla::SampleOps.loop_up(File.expand_path(spec["input"]), File.expand_path(spec["output"]),
                                            bars: spec.fetch("bars").to_i, bpm: spec.fetch("bpm").to_f,
                                            crossfade_ms: spec.fetch("crossfade_ms", 10).to_i)
      { "action" => "loop", "output" => dest, "info" => info }
    when "demux"
      stems = Dilla::Demux.separate(File.expand_path(spec["input"]), File.expand_path(spec["output"]),
                                    model: spec.fetch("model", "htdemucs"),
                                    two_stems: spec["two_stems"], shifts: spec.fetch("shifts", 1),
                                    overlap: spec.fetch("overlap", 0.25),
                                    float32: spec.fetch("float32", false))
      { "action" => "demux", "stems" => stems }
    end
  end

  def parse_flags(opts, args)
    until args.empty?
      parse_flag(opts, args, args.shift)
    end
  end

  def parse_flag(opts, args, flag)
    value_flag = ->(name) {
      v = args.shift
      abort "dilla: #{flag} needs a value" unless v
      opts.public_send("#{name}=", v)
    }
    return if parse_option(opts, args, flag, value_flag)
    return if parse_sample_option(opts, args, flag, value_flag)
    return if parse_switch(opts, flag)

    abort "dilla: unknown flag #{flag.inspect} (see --help)"
  end

  def parse_option(opts, args, flag, value_flag)
    case flag
    when "--out" then value_flag.call(:out)
    when "--progression" then value_flag.call(:progression)
    when "--drums" then value_flag.call(:drums)
    when "--profile" then value_flag.call(:profile)
    when "--groove" then value_flag.call(:groove)
    when "--bpm" then value_flag.call(:bpm)
    when "--bars" then value_flag.call(:bars)
    when "--kit" then value_flag.call(:kit)
    when "--voice" then value_flag.call(:voice)
    when "--rig", "--effect-rig" then value_flag.call(:rig)
    when "--sonitex" then value_flag.call(:sonitex)
    when "--sonitex-instances" then value_flag.call(:sonitex_instances)
    when "--vcs" then value_flag.call(:vcs)
    when "--drum-balance" then value_flag.call(:drum_balance)
    when "--chord-balance" then value_flag.call(:chord_balance)
    when "--seed" then value_flag.call(:seed)
    when "--performer" then value_flag.call(:performer)
    when "--style" then value_flag.call(:style)
    when "--piece" then value_flag.call(:piece)
    when "--form" then value_flag.call(:form)
    end
  end

  def parse_sample_option(opts, args, flag, value_flag)
    case flag
    when "--decision", "--sha256"
      abort "dilla: #{flag} is only valid with review" unless opts.mode == :review
      opts.extra[flag.delete_prefix("--")] = args.shift or abort "dilla: #{flag} needs a value"
    when "--max-duration" then value_flag.call(:max_duration)
    when "--sample-vol" then value_flag.call(:sample_vol)
    when "--sample-weight" then value_flag.call(:sample_weight)
    when "--sample-slices" then value_flag.call(:sample_slices)
    when "--sample-loop" then value_flag.call(:sample_loop)
    when "--midi-out" then value_flag.call(:midi_out)
    end
  end

  def parse_switch(opts, flag)
    case flag
    when "--no-stems" then opts.no_stems = true
    when "--video" then opts.video = true
    when "--no-video" then opts.video = false
    when "--mp3" then opts.mp3 = true
    when "--midi" then opts.midi = true
    when "--foley" then opts.foley = true
    when "--sample-motif" then opts.sample_motif = true
    when "--no-sample-motif" then opts.sample_motif = false
    when "--overwrite" then opts.overwrite = true
    when "--random" then opts.mode = :random
    when "--showcase" then opts.mode = :showcase
    when "--list" then opts.mode = :list
    else return false
    end
    true
  end

  def help_text
    "#{usage}#{take_commands}#{help_text_sample_flip}"
  end

  def usage
    <<~TEXT
      dilla #{VERSION} - the STUDIO beat engine
      usage:
        ruby dilla.rb                            render the melody merge demo (haunted-fridge, 2 bars)
        ruby dilla.rb --showcase [--no-video] --out X   render the section-aware 24-bar showcase
        ruby dilla.rb --list                     progressions, drums, grooves and profiles
        ruby dilla.rb --random --out X           random progression, random drums
        ruby dilla.rb --style PROFILE             j_dilla/flying_lotus/jazz_soul/funk/
                                                 ambient/drum_and_bass/noise_sound_design/royksopp
        ruby dilla.rb --random --out PATH         random progression and drum grammar
        ruby dilla.rb --progression N|--id --out PATH
            [--drums ID] [--profile P] [--groove 0.85-1.25] [--bpm X] [--bars N]
            [--kit K] [--voice V] [--rig R] [--sonitex P] [--sonitex-instances N]
            [--form arc|unchanged]  intentional musical development or original score
            [--vcs 0.0-1.0] [--drum-balance ±dB] [--chord-balance ±dB]
            [--seed N] [--performer ID] [--mp3] [--midi] [--midi-out PATH] [--foley]
            [--overwrite]  replace existing regular output files deliberately
    TEXT
  end

  def take_commands
    <<~TEXT
        ruby dilla.rb reference URL|FILE [--style j_dilla|industrial_techno|general]
            [--no-stems] [--max-duration S]
            optional yt-dlp download + bounded Ruby spectral analysis of the mix;
            no Python, Demucs, NumPy, SciPy or native gem is required.
        ruby dilla.rb concrete --out PATH [--bpm X] [--bars N] [--seed N]
        ruby dilla.rb industrial-techno --out PATH [--bpm X] [--bars N] [--piece ID]
        ruby dilla.rb output-path dilla-render-directory [ISO8601]
        ruby dilla.rb output-path reference-root
      ruby dilla.rb audit PATH.wav              verify sidecars, WAV structure and checksums
      ruby dilla.rb compare TAKE.wav TAKE2.wav  compare verified take evidence, no edits
      ruby dilla.rb battle dilla.wav trym.wav  compare actual PCM, await blind listening
      ruby dilla.rb review TAKE.wav --decision approve|reject --sha256 HASH
                                                 explicitly record operator listening decision
      ruby dilla.rb reproduce TAKE.provenance.json --out replay.wav
                                                 rerender the WAV only; verify source/runtime fingerprints
      ruby dilla.rb fx IN.wav OUT.wav [--rack donuts] [--bpm X]
                                                 apply a named Outboard rack through ffmpeg
      ruby dilla.rb fx-selftest                    verify the seven FX stages with null tests
      ruby dilla.rb measure TAKE.wav [TAKE2.wav]   mix measurements, or A/B deltas
      ruby dilla.rb sample crop IN.wav OUT.wav START_SEC [LEN_SEC]
      ruby dilla.rb sample loop IN.wav OUT.wav --bars N --bpm X [--crossfade-ms MS]
      ruby dilla.rb sample demux IN.wav OUT_DIR [--stems vocals] [--model htdemucs]
                                                 [--shifts N] [--overlap X] [--float32]
    TEXT
  end

  def help_text_sample_flip
    <<~TEXT
        ruby dilla.rb audition ID --out PATH    render the first four bars at a reference level
        ruby dilla.rb mirror                    write the shared scores into dilla.html
        ruby dilla.rb demo-each                  catalogue, one mp3 per track
      sample flip:
        SAMPLE_LOOP=rights-cleared.wav [--sample-vol 0.42] [--sample-weight 0.6] [--sample-slices 8]
                                                 [--sample-motif] arrange the slices as a motif
    TEXT
  end

  # A named flag that matches nothing is a typo, not a request for the default.
  class UsageError < ArgumentError; end

  def run(argv)
    return Studio::Api.respond(api_actions, argv:) if Studio::Api.requested?(argv)

    argv = interactive_argv if argv.empty? && interactive_wizard&.tty?
    opts = parse_cli(argv)
    dispatch(opts)
  end

  # The same dispatch the CLI uses, returned rather than only printed, so the
  # API and the command line share one behaviour.
  def dispatch(opts)
    case opts.mode
    when :help then puts help_text
    when :output_path then output_path(opts)
    when :audit then puts JSON.pretty_generate(audit_render(opts.source, overwrite: opts.overwrite))
    when :compare then puts JSON.pretty_generate(compare_takes(opts.extra.fetch("paths")))
    when :battle then puts JSON.pretty_generate(compare_engine_audio(opts.extra.fetch("paths")))
    when :review then review_command(opts)
    when :reproduce then reproduce_command(opts)
    when :list then print_list
    when :mirror then mirror_page
    when :fx then puts JSON.pretty_generate(apply_fx(opts))
    when :measure then puts JSON.pretty_generate(measure_paths(opts))
    when :sample then puts JSON.pretty_generate(apply_sample(opts))
    when :fx_selftest then fx_selftest_command
    when :reference then reference(opts)
    when :audition then render_audition(opts)
    when :concrete then render_concrete(opts)
    when :industrial_techno then render_industrial_techno(opts)
    when :demo_each then demo_each(opts)
    when :random then random_render(opts)
    when :showcase then showcase(opts)
    else render(opts)
    end
  end

  def review_command(opts)
    puts JSON.pretty_generate(record_listening_review(opts.source, decision: opts.extra["decision"],
                                                     sha256: opts.extra["sha256"]))
  end

  def reproduce_command(opts)
    puts JSON.pretty_generate(reproduce_render(opts.source, out: opts.out, overwrite: opts.overwrite))
  end

  def fx_selftest_command
    ok = Dilla::VerifyFx.verify!(colour: false)
    puts ok ? "fx self-test: ok" : "fx self-test: FAILED"
    abort "fx self-test failed" unless ok
  end

  # The API actions MASTER reaches over the subprocess boundary. `args` mirrors
  # the CLI argv, so one grammar serves both; "list" returns the catalogue as
  # data instead of the printed table.
  def api_actions
    {
      "list" => ->(_request) { api_catalogue },
      "form_plan" => lambda do |request|
        bars = Integer(request.fetch("bars", 16))
        raise ArgumentError, "form needs 1..128 bars" unless bars.between?(1, 128)
        form = request.fetch("form", "arc")
        form == "unchanged" ? [] : CompositionForm.new(form, bars:).plan
      end,
      "compare_takes" => ->(request) { compare_takes(request.fetch("paths")) },
      "compare_engine_audio" => ->(request) { compare_engine_audio(request.fetch("paths")) },
      "render" => lambda do |request|
        opts = parse_cli(Array(request["args"]).map(&:to_s))
        raise ArgumentError, "listening decisions require the explicit operator CLI" if opts.mode == :review
        dispatch(opts)
      end,
      "reference" => ->(request) { dispatch(parse_cli(["reference", *Array(request["args"]).map(&:to_s)])) },
      "output_path" => ->(request) { api_output_path(request) },
    }
  end

  def api_catalogue
    {
      "progressions" => progressions.map { |p| p["id"] },
      "drum_patterns" => catalogue.fetch("drum_patterns").keys.reject { |k| k == "comment" },
      "groove_profiles" => catalogue.fetch("groove_profiles").keys.reject { |k| k == "comment" },
      "kits" => catalogue.fetch("kits").keys.reject { |k| k == "comment" },
      "voices" => voices.keys,
      "rigs" => catalogue.fetch("rigs").keys.reject { |k| k == "comment" },
      "styles" => %w[j_dilla flying_lotus jazz_soul funk ambient drum_and_bass noise_sound_design royksopp industrial_techno],
      "forms" => ["unchanged", *catalogue.fetch("composition_forms").keys],
    }
  end

  def api_output_path(request)
    kind = request["kind"].to_s
    opts = Options.new
    opts.mode = :output_path
    opts.source = kind
    opts.output_at = Time.iso8601(request["at"]) if request["at"]
    # output_path prints a bare path; capture it as the API's string result.
    require "stringio"
    buffer = StringIO.new
    original = $stdout
    $stdout = buffer
    output_path(opts)
    $stdout = original
    buffer.string.strip
  end

  # The STUDIO tools are interactive CLIs: run with no arguments and the tool
  # asks. The answers are turned back into the argv parse_cli already
  # understands, so the flag path stays the single source of behaviour.
  def interactive_wizard
    return @interactive_wizard if defined?(@interactive_wizard)

    require_relative "../repligen/interactive"
    @interactive_wizard = Studio::Interactive.new
  rescue LoadError
    @interactive_wizard = nil
  end

  def interactive_argv
    wizard = interactive_wizard
    styles = %w[j_dilla flying_lotus jazz_soul funk ambient drum_and_bass noise_sound_design royksopp industrial_techno]
    style = wizard.choose("Which style?", styles, default: "j_dilla")
    out = wizard.ask("Write the render to", default: default_out_dir)
    argv = ["--style", style, "--out", out]
    if style == "industrial_techno"
      argv = ["industrial-techno", "--out", out]
    elsif wizard.confirm("Pick a progression for me?", default: true)
      argv << "--random"
    end
    argv << "--bars" << wizard.number("Bars", default: 24, range: 1..256).to_s
    argv << "--mp3" if wizard.confirm("Render an mp3?", default: true)
    argv << "--midi" if wizard.confirm("Render a MIDI score?", default: false)
    argv
  end

  def default_out_dir
    require_relative "../repligen/output_paths"
    Studio::OutputPaths.dilla_render_directory
  rescue ArgumentError => error
    raise UsageError, error.message
  end

  def output_path(opts)
    require_relative File.join("..", "repligen", "output_paths")
    case opts.source
    when "dilla-render-directory"
      puts Studio::OutputPaths.dilla_render_directory(at: opts.output_at)
    when "reference-root"
      puts Studio::OutputPaths.reference_root
    else
      abort "output-path: unknown kind #{opts.source.inspect}"
    end
  end

  def print_list
    puts "Progressions:"
    progressions.each_with_index do |p, i|
      source_tag = {
        "artist_verified" => "[restored]",
        "chart_reference" => "[chart]",
        "engine_study" => "[study]",
        "engine" => "[original]",
        "recovered" => "[recovered]"
      }.fetch(p["source"], "")
      tempo = p["bpm"] ? "#{p['bpm']} BPM" : "tempo not pinned"
      puts format("  %2d  %-18s %-28s %s %s", i + 1, p["id"], p["title"].to_s[0, 28],
                  "#{p['key']} #{tempo}", source_tag)
    end
    puts "Source note: [restored] marks the recovered legacy table; it is not an independent transcription verdict."
    puts "Drum patterns: #{catalogue.fetch('drum_patterns').keys.reject { |k| k == 'comment' }.join(', ')}"
    puts "Groove profiles: #{catalogue.fetch('groove_profiles').keys.reject { |k| k == 'comment' }.join(', ')}"
    puts "Kits: #{catalogue.fetch('kits').keys.reject { |k| k == 'comment' }.join(', ')}"
    puts "Voices: #{catalogue.fetch('voices').keys.join(', ')}"
    puts "Rigs: #{catalogue.fetch('rigs').keys.reject { |k| k == 'comment' }.join(', ')}"
    puts "Sonitex: #{catalogue.fetch('sonitex').keys.reject { |k| k == 'comment' }.join(', ')}"
    puts "Performers: #{catalogue.fetch('performers').map { |p| p['id'] }.join(', ')}"
  end

  def showcase(opts)
    show = showcase_data
    profile = catalogue.fetch("production_profiles", {}).fetch(opts.style.to_s, {})
    opts.progression ||= profile["progression"] || show.fetch("progression")
    opts.kit ||= profile["kit"] || show.fetch("kit")
    opts.voice ||= profile["voice"] || show.fetch("voice")
    opts.rig ||= profile["rig"] || show.fetch("rig")
    opts.sonitex ||= profile["sonitex"] || show.fetch("sonitex")
    opts.drums ||= profile["drums"]
    opts.sonitex_instances = show.fetch("sonitex_instances") unless opts.sonitex_instances && opts.sonitex_instances != 1
    opts.vcs ||= show.fetch("vcs").to_s
    opts.bpm ||= (profile["bpm"] || show.fetch("bpm")).to_s
    opts.foley = true if profile["foley"] && !opts.foley
    opts.bars ||= Array(show["arrangement"]).sum { |section| section.fetch("bars", 0).to_i } if opts.style.to_s == "j_dilla"
    render(opts, showcase: (opts.style.to_s == "j_dilla" ? show : show.merge("arrangement" => [])))
  end

  def random_render(opts)
    rnd = Random.new
    opts.progression = (1..progressions.length).to_a.sample(random: rnd).to_s
    opts.drums ||= catalogue.fetch("drum_patterns").keys.reject { |k| k == "comment" }.sample(random: rnd)
    render(opts)
  end

  def demo_each(command_opts)
    dest = destination_root
    names = progressions.each_with_index.map { |p, i| format("%02d_%s", i + 1, p["id"]) }
    outputs = names.flat_map do |name|
      base = File.join(dest, name)
      ["#{base}.wav", "#{base}.mp3", "#{base}.quality.json", "#{base}.session.json", "#{base}.provenance.json"]
    end
    outputs << File.join(dest, "demo_manifest.tsv")
    refuse_existing_outputs!(outputs, overwrite: command_opts.overwrite)
    manifest = []
    progressions.each_with_index do |p, i|
      opts = Options.new
      opts.progression = (i + 1).to_s
      opts.seed = Digest::SHA256.hexdigest("demo-each #{p['id']}")[0, 8].to_i(16).to_s
      name = format("%02d_%s", i + 1, p["id"])
      out = File.join(dest, "#{name}.mp3")
      opts.out = out
      opts.mp3 = true
      opts.overwrite = command_opts.overwrite
      result = render(opts, quiet: true)
      manifest << [name, p["id"], result[:seed], result[:performer], p["bpm"], result[:bpm]].join("\t")
      puts "demo-each: #{out}"
    end
    Dilla.atomic_write(File.join(dest, "demo_manifest.tsv"), manifest.join("\n") << "\n")
    puts "demo-each: wrote #{progressions.length} renders and demo_manifest.tsv into #{dest}"
  end

  def destination_root
    env = ENV["DILLA_OUTPUT_DIR"].to_s.strip
    dir = if env.empty?
            require_relative File.join("..", "repligen", "output_paths")
            Studio::OutputPaths.dilla_render_directory
          else
            File.expand_path(env)
          end
    FileUtils.mkdir_p(dir)
    dir
  end
end

module Dilla
  module_function

  # random source

  # One seeded stream for the whole render: a render is reproducible from its
  # seed, and the seed is recorded in the provenance sidecar.
  class Rng
    def initialize(seed)
      @seed = seed.nil? ? Random.new.rand(1..999_999_999) : Integer(seed)
      @rng = Random.new(@seed)
    end

    attr_reader :seed

    def rand(range = nil)
      range ? @rng.rand(range) : @rng.rand
    end

    def pick(array)
      array.fetch(@rng.rand(array.length))
    end

    def chance(p) = @rng.rand < p

    # Gaussian-ish jitter in ms from a sigma. The tail is clamped at three
    # sigma: an unbounded draw can move a hit far enough to break the pocket,
    # and the clamp changes no ordinary draw.
    def jitter_ms(sigma)
      return 0.0 if sigma.to_f <= 0

      u1 = @rng.rand
      u2 = @rng.rand
      value = Math.sqrt(-2.0 * Math.log(u1 + 1e-12)) * Math.cos(2.0 * Math::PI * u2) * sigma
      value.clamp(-3.0 * sigma, 3.0 * sigma)
    end
  end

  # A hit's velocity breathes with its phrase instead of jittering on its own.
  # The drift is deterministic from lane and bar, so a render stays reproducible
  # and two hits in the same phrase share their lean.
  LANE_DRIFT_PHASE = { "kick" => 0.0, "snare" => 1.3, "hat" => 2.1, "ghost" => 3.4 }.freeze
  PHRASE_BARS = 2.0
  DRIFT_DEPTH = 0.02

  def velocity_drift(lane, bar)
    phase = LANE_DRIFT_PHASE.fetch(lane.to_s, 0.0)
    phrase = (bar.to_f / PHRASE_BARS).floor
    DRIFT_DEPTH * Math.sin(2.0 * Math::PI * (phrase / 16.0) + phase)
  end

  def velocity_scale(lane, bar, rng)
    velocity_drift(lane, bar) + (rng.jitter_ms(1.1) / 100.0)
  end

  # A closed hat at nearly the same instant as an open hat is masked by it;
  # drop the masked hit rather than stack two decays into one transient. The
  # window is half a sixteenth, so the next hat in the pattern survives.
  def suppress_hat_overlap(events, ring_s)
    opens = events.select { |event| event.lane == :open_hat }.map(&:time).sort
    return events if opens.empty?

    events.reject do |event|
      event.lane == :hats && opens.any? { |time| time < event.time && event.time < time + ring_s }
    end
  end

  # chord parsing

  NOTE_RE = /\A([A-G])([#b]?)(.*)\z/.freeze

  # Parses "Ab13", "Fm9", "Dbmaj9#11", "C7b9", "D7alt", "Gsus4", "C6/9",
  # "Dm7b5", "E7#9", "Bb/E" slash bass. Returns pitch-class intervals.
  module ChordParser
    module_function

    def parse(symbol, theory)
      m = NOTE_RE.match(symbol.strip) or raise ArgumentError, "cannot parse chord #{symbol.inspect}"
      root_name = m[1] + m[2]
      rest = m[3]
      quality, modifiers, bass = split_quality(rest)
      table = theory.fetch("qualities")
      intervals = quality == "13sus" ? [0, 5, 7, 10, 14, 21] : table[quality]
      unless intervals.is_a?(Array) && !intervals.empty?
        raise ArgumentError,
              "unknown chord quality #{quality.inspect} in #{symbol.inspect}; supported: #{table.keys.sort.join(', ')}"
      end
      intervals = apply_modifiers(intervals, modifiers)
      root_pc = theory.fetch("keys").fetch(root_name) { raise ArgumentError, "unknown root #{root_name}" }
      bass_pc = if bass
                  theory.fetch("keys").fetch(bass) do
                    raise ArgumentError, "unknown slash-bass note #{bass.inspect} in #{symbol.inspect}"
                  end
                end
      named_voicing = theory.fetch("named_voicings", {}).fetch(symbol, nil)
      {
        root: root_pc, intervals: intervals.uniq.sort, quality: quality,
        bass: bass_pc, symbol: symbol, voicing_midi: named_voicing
      }
    end

    def split_quality(rest)
      rest, bass = split_slash_bass(rest)
      resolved = resolve_legacy_spelling(rest, bass)
      return resolved if resolved

      rest, modifiers = peel_tension_modifiers(rest)
      [parse_base_quality(rest), modifiers, bass]
    end

    def split_slash_bass(rest)
      bass = nil
      if (i = rest.rindex("/"))
        candidate = rest[(i + 1)..]
        if candidate.match?(/\A[A-G][#b]?\z/)
          bass = candidate
          rest = rest[0...i]
        elsif !candidate.match?(/\A\d+\z/)
          raise ArgumentError, "unknown slash-bass note #{candidate.inspect}"
        end
      end
      [rest, bass]
    end

    # These spellings belong to the historical record charts. Keep their
    # labels on the chord event, while resolving them to usable harmony.
    def resolve_legacy_spelling(rest, bass)
      aliases = {
        "m7fil" => ["m9", []],
        "7climax" => ["9", []],
        "m11nc" => ["m11", []],
        "7nc" => ["7", []],
        "maj9nc" => ["maj9", []],
        "Maj13s11" => ["maj13", ["#11"]],
        "Maj7overG" => ["maj7", []]
      }
      if aliases.key?(rest)
        quality, legacy_modifiers = aliases.fetch(rest)
        bass ||= "G" if rest == "Maj7overG"
        return [quality, legacy_modifiers, bass]
      end
      return ["7alt", [], bass] if rest == "7alt"

      nil
    end

    def peel_tension_modifiers(rest)
      modifiers = []
      while rest.match?(/(b5|#5|b9|#9|#11|b13)\z/)
        rest = rest.sub(/(b5|#5|b9|#9|#11|b13)\z/) { modifiers.unshift(Regexp.last_match(1)); "" }
      end
      [rest, modifiers]
    end

    def parse_base_quality(rest)
      case rest
      when "", "maj", "M" then "maj"
      when "m", "min", "-" then "m"
      when "mMaj", "mM" then "mMaj7"
      when "mMaj7", "mM9" then rest == "mM9" ? "mMaj9" : "mMaj7"
      when "mMaj9", "mmaj9" then "mMaj9"
      else rest
      end
    end

    def apply_modifiers(intervals, modifiers)
      additions = { "b5" => 6, "#5" => 8, "b9" => 13, "#9" => 15, "#11" => 18, "b13" => 20 }
      replacements = { "b5" => 7, "#5" => 7, "b9" => 14, "#9" => 14, "#11" => 17, "b13" => 21 }
      modifiers.each do |mod|
        natural = replacements.fetch(mod)
        intervals = intervals.reject { |value| value % 12 == natural % 12 }
        intervals |= [additions.fetch(mod)]
      end
      intervals.compact.uniq.sort
    end
  end

  # voicing

  # Turns chord pitch classes into playable MIDI voicings. The bass owns
  # the root; the keys own the colour — the Rhodes practice behind the
  # recovered Slum Village transcriptions. Each chord sets three or four
  # tones: the shell defines the function, the extension defines the
  # colour, the 5th fills only what remains. Candidate stacks are scored
  # on total voice-leading motion from the previous chord, compact spread
  # and a top voice left in singing range.
  class Voicer
    TOP_RANGE = (67..84).freeze
    INNER_RANGE = (48..72).freeze
    LOWEST_VOICE = 48
    HIGHEST_VOICE = 92
    # A voice may not travel further than a perfect fifth between chords.
    # This is a constraint, not a preference: no amount of top-register
    # brightness or compactness buys back a leap that size.
    MAX_LEAD = 7

    def initialize(theory)
      @theory = theory
    end

    # chords: array of parsed chords; returns array of [midi notes]
    def voice(chords, rng, opts = {})
      out = []
      previous = nil
      chords.each do |chord|
        voiced = voice_one(chord, previous)
        out << voiced
        previous = voiced
      end
      out
    end

    def voice_one(chord, previous)
      if chord[:voicing_midi].is_a?(Array)
        named = named_voicing(chord[:voicing_midi], previous)
        return named if named
      end
      quartal = quartal_stack(chord)
      return quartal if quartal && within_lead?(quartal, previous)

      tone_sets = [chord_tones(chord), chord_tones(chord)[0...-1]].reject { |set| set.length < 3 }
      candidates = tone_sets.flat_map { |tone_set| candidate_stacks(tone_set) }
      # Two constraints are structural rather than preferential: the top voice
      # stays in singing register and no voice leaps more than a fifth. They
      # filter the pool before scoring, and relax one at a time only when a
      # tone set admits nothing — a leap is the worse of the two failures.
      pool = candidates.select { |stack| singing_top?(stack) && within_lead?(stack, previous) }
      pool = candidates.select { |stack| within_lead?(stack, previous) } if pool.empty?
      pool = candidates.select { |stack| singing_top?(stack) } if pool.empty?
      pool = candidates if pool.empty?
      pool.min_by { |stack| [score(stack, previous), stack.last - stack.first] } ||
        [chord[:root] + 60]
    end

    private

    # Source-specific grips are exact pitch lists recovered with the historical
    # transcriptions. Octave placement may move, but the internal grip does not.
    def named_voicing(notes, previous)
      base = notes.map(&:to_i).sort
      return if base.length < 3

      candidates = (-2..3).map { |octaves| base.map { |note| note + octaves * 12 } }
                          .select { |stack| stack.all? { |note| note.between?(24, 108) } && singing_top?(stack) }
      return if candidates.empty?

      pool = candidates.select { |stack| within_lead?(stack, previous) }
      pool = candidates if pool.empty?
      pool.min_by { |stack| [score(stack, previous), stack.last - stack.first] }
    end

    # A minor-eleventh shell can float in fourths from the fifth:
    # Cm11 = G-C-F-Bb-Eb. Use it only when every pitch is in the parsed chord.
    def quartal_stack(chord)
      return unless chord[:quality] == "m11"

      pitch_classes = chord[:intervals].map { |interval| interval % 12 }
      return unless [0, 3, 5, 7, 10].all? { |pitch_class| pitch_classes.include?(pitch_class) }

      start_pc = (chord[:root] + 7) % 12
      start = LOWEST_VOICE + ((start_pc - (LOWEST_VOICE % 12)) % 12)
      stack = Array.new(5) { |index| start + index * 5 }
      singing_top?(stack) ? stack : nil
    end

    # 3rd and 7th define the function; one extension defines the colour
    # (9th, #11th, 6th or the altered tension); the 5th fills only what
    # remains. The root is never stacked while a bass lane carries it.
    # Intervals are root-relative; each tone returns as an absolute pitch
    # class.
    def chord_tones(chord)
      root_pc = chord[:root] % 12
      rel = chord[:intervals].reject { |iv| iv % 12 == 0 }
      shell = [rel.find { |s| [3, 4].include?(s % 12) },
               rel.find { |s| [10, 11].include?(s % 12) }].compact
      colours = [1, 2, 5, 6, 9].map { |c| rel.find { |s| s % 12 == c } }
                                .compact.first(2)
      picks = shell + colours
      fifth = rel.find { |s| s % 12 == 7 }
      picks << fifth if picks.length < 4 && fifth
      picks << 0 if picks.length < 3
      picks.first(4).uniq.map { |iv| (root_pc + iv) % 12 }
    end

    # Every ascending arrangement of the pitch classes that fits the register
    # window, lowest voice first. The old generator produced a single shape
    # per tone set — root position pushed up into the top octave — which left
    # the compactor with nothing to choose from and forced leaps it then had
    # to accept.
    def candidate_stacks(tone_set, lowest = LOWEST_VOICE, highest = HIGHEST_VOICE)
      build = lambda do |stack, remaining|
        if remaining.empty?
          [stack]
        else
          remaining.flat_map.with_index do |pitch_class, index|
            note = pitch_class % 12
            note += 12 while note < (stack.empty? ? lowest : stack.last + 1)
            next [] if note > highest

            build.call(stack + [note], remaining[0...index] + remaining[index + 1..])
          end
        end
      end
      build.call([], tone_set)
    end

    # Match voices one-to-one, not independently to the nearest old note.
    # The previous check let several new notes claim the same pitch and called
    # that voice-leading even when the other voices had disappeared.
    def within_lead?(stack, previous)
      return true unless previous

      current = stack.map(&:to_i)
      prior = previous.map(&:to_i)
      return false if current.empty? || prior.empty?

      smaller, larger = current.length <= prior.length ? [current, prior] : [prior, current]
      candidates = smaller.map do |note|
        larger.each_index.select { |index| (larger[index] - note).abs <= MAX_LEAD }
      end
      return false if candidates.any?(&:empty?)

      order = (0...smaller.length).sort_by { |index| candidates[index].length }
      assign = lambda do |position, used|
        return true if position == order.length

        candidates.fetch(order.fetch(position)).any? do |candidate|
          next false if used[candidate]

          used[candidate] = true
          matched = assign.call(position + 1, used)
          used[candidate] = false
          matched
        end
      end
      assign.call(0, Array.new(larger.length, false))
    end

    def singing_top?(stack)
      stack.last.between?(TOP_RANGE.begin, TOP_RANGE.end)
    end

    def score(stack, previous)
      s = 0.0
      if previous
        # Harrison & Pearce's voice-leading distance: the minimum, over all
        # legal pairings of the two note sets, of the taxicab sum between
        # matched notes. The index-aligned sum this replaces misstates motion
        # whenever the stacks reorder, and matched (not aligned) motion is the
        # dominant harmony factor for jazz in their corpus model.
        s += matched_cost(stack, previous) * 10.0
        stack.each do |note|
          gap = previous.map { |p| (p - note).abs }.min
          s += (gap - MAX_LEAD) * 12.0 if gap > MAX_LEAD
        end
      end
      # A minor second inside one close voicing reads as a mistake, not a
      # tension: the 9th belongs an octave above the 3rd, not beside it.
      stack.each_cons(2) { |low, high| s += 60.0 if high - low == 1 }
      spread = stack.last - stack.first
      s += (spread - 22) * 0.4 if spread > 22
      s += (12 - spread) * 0.3 if spread < 12
      s += 8 unless singing_top?(stack)
      s += 6 if stack.first < 52
      s
    end

    # Minimum-cost bijection from the smaller set onto a subset of the larger
    # one; unmatched larger voices ride free, as in chord pairs of unequal
    # size. Branch-and-bound over at most five voices keeps this trivial.
    def matched_cost(current, prior)
      current = current.map(&:to_i)
      prior = prior.map(&:to_i)
      smaller, larger = current.length <= prior.length ? [current, prior] : [prior, current]
      best = nil
      used = Array.new(larger.length, false)
      assign = lambda do |position, total|
        if position == smaller.length
          best = total if best.nil? || total < best
          next
        end
        larger.each_index do |index|
          next if used[index]

          cost = (larger[index] - smaller[position]).abs
          next if best && total + cost >= best

          used[index] = true
          assign.call(position + 1, total + cost)
          used[index] = false
        end
      end
      assign.call(0, 0)
      best || current.zip(prior).sum { |(a, b)| (a - b).abs }
    end
  end

  # Scale tones for melody over a chord.
  def scale_for(chord, theory)
    scale_name = theory.fetch("scale_for_chord").fetch(chord[:quality], "dorian")
    theory.fetch("scales").fetch(scale_name)
  end
end

module Dilla
  # sequencing

  # One musical event. time is seconds from render start (already includes all
  # groove math); the renderer turns lanes into samples.
  Event = Struct.new(:time, :dur, :lane, :midi, :vel, :meta)

  class Groove
    PPQN = 96

    def initialize(bpm:, swing:, profile:, performer:)
      @bpm = bpm.to_f
      @swing = swing.to_f.clamp(50.0, 66.0)
      @profile = profile
      @performer = performer
    end

    attr_reader :bpm

    def beat_s = 60.0 / @bpm
    def bar_s = beat_s * 4.0
    def sixteenth_s = bar_s / 16.0
    def eighth_s = bar_s / 8.0

    # MPC swing: the off-16th slides from the middle (50%) toward the triplet
    # (66%). Swing percent *is* the off-16th's position within the eighth, so
    # the slide spans the clamp (50..66) across that range: 54 lands in the
    # documented pocket, 66 lands exactly on the triplet.
    def swing_delay_s(lane = nil)
      lane_swing = lane && @profile.fetch("swing_by_lane", {}).fetch(lane.to_s, @swing)
      amount = (lane_swing || @swing).to_f.clamp(50.0, 66.0)
      position = 0.5 + ((amount - 50.0) / 16.0) * (2.0 / 3.0 - 0.5)
      (position - 0.5) * eighth_s
    end

    def step_offset_ms(lane, step)
      map = @profile.fetch("step_offsets_ms", {}).fetch(lane.to_s, {})
      (map[step.to_s] || (step.odd? ? map["odd"] : nil) || 0.0).to_f
    end

    def nudge(lane)
      nudge = @profile.fetch("nudge", {})
      base = { "kick" => 16.0, "snare" => -11.0, "hat" => -5.0, "ghost" => 8.0 }.fetch(lane, 0.0)
      (nudge.fetch(lane, base).to_f * (1.0 + @performer.fetch("kick_bias", 0.0)))
    end

    # The clap leads the backbeat, setting an early reference point for the ear.
    def clap_early_ms
      nudges = @profile.fetch("nudge", {})
      nudges.fetch("soulclap", nudges.fetch("snare", -11.0).to_f - 8.0).to_f
    end

    def spread(lane)
      @profile.fetch("spread_ms", 8.0) * (lane == "kick" ? 1.35 : 1.0)
    end

    def drag_s = @profile.fetch("drag_ms", 0.0) / 1000.0

    def quantize_strength(lane)
      map = @profile.fetch("quantize_strength", {})
      map.fetch(lane.to_s, map.fetch("default", 0.0)).to_f.clamp(0.0, 1.0)
    end

    # MPC timing-correct strength: 0 leaves the played time alone, 1 snaps to
    # the nearest 16th, and values between pull proportionally. The lane's own
    # strength keeps hats near the grid while the snare is corrected harder.
    def soft_quantize(time, lane)
      strength = quantize_strength(lane)
      return time if strength <= 0.0

      grid = (time / sixteenth_s).round * sixteenth_s
      time + (grid - time) * strength
    end

    def ghost_notes? = @profile.fetch("ghost_notes", false)
  end

  # The recovered musical arc governs event density and attention, not the
  # measured lane timing or the notes in a sourced voicing. No new RNG draws:
  # the unshaped performance remains a reproducible A/B control.
  class CompositionForm
    attr_reader :name, :bars

    def initialize(name, bars:)
      @name = name.to_s
      @bars = Integer(bars)
      raise ArgumentError, "form needs 1..128 bars" unless @bars.between?(1, 128)
      @phases = Dilla.catalogue.fetch("composition_forms").fetch(@name) do
        raise ArgumentError, "unknown composition form #{@name.inspect}"
      end.fetch("phases")
    end

    def phase(bar)
      @phases.fetch(([bar.to_i, 0].max * @phases.length / bars).clamp(0, @phases.length - 1))
    end

    def plan
      (0...bars).map { |bar| phase(bar).merge("bar" => bar + 1) }
    end

    def apply(events, bar_seconds:, seed:)
      events.transform_values do |notes|
        notes.each_with_index.filter_map do |event, index|
          bar = (event.time / bar_seconds).floor.clamp(0, bars - 1)
          row = phase(bar)
          next unless keep?(event, row, index, seed)

          take = event.dup
          take.vel = (event.vel * weight(event.lane, row)).clamp(0.01, 1.0)
          take
        end
      end
    end

    def keep?(event, row, index, seed)
      return true if %i[kick snare chord bass].include?(event.lane)
      # Retain a supplied or generated melodic phrase's notes; shape its
      # foreground by articulation instead of randomly deleting its contour.
      return true if event.lane == :melody

      threshold = (0.70 + row.fetch("density") * 0.30 - row.fetch("space") * 0.45).clamp(0.35, 1.0)
      value = Digest::SHA256.hexdigest([seed, event.lane, index].join(":"))[0, 8].to_i(16) / 4_294_967_296.0
      value < threshold
    end

    def weight(lane, row)
      foreground = row.fetch("foreground")
      group = case lane
              when :chord, :bass then "harmony"
              when :melody then "melody"
              when :foley then "counterpoint"
              else "drums"
              end
      featured = group == foreground ||
                 (group == "drums" && %w[rhythm groove].include?(foreground)) ||
                 (group == "melody" && foreground == "upper_voice")
      return 1.0 if featured
      return 0.85 if %i[kick snare bass].include?(lane) && foreground == "space"

      level = 0.70 + row.fetch("density") * 0.25
      level *= 0.65 if foreground == "space"
      level *= 0.82 if group == "melody" && row.fetch("response") == "answer"
      level *= 0.85 + row.fetch("tension") * 0.15 if group == "counterpoint"
      level
    end

    # Original melodic phrases reuse a small contour; adapt each target to
    # the allowed pitch set of the current chord. Contrary motion is a
    # preference, never an excuse to introduce a disallowed pitch.
    MOTIF = [0, 2, 5, 2, 0, -2, 2, 0].freeze

    def self.motif_note(candidates, anchor:, index:, previous:, bass_motion:)
      target = anchor + MOTIF.fetch(index % MOTIF.size)
      candidates.min_by do |pitch|
        motion = previous ? pitch - previous : 0
        same_direction = motion * bass_motion > 0 ? 1 : 0
        [(pitch - target).abs + same_direction, same_direction, motion.abs, pitch]
      end
    end

    def self.evidence(events, bars:, bar_seconds:, form: nil)
      rows = Array.new(bars) { |bar| { "bar" => bar + 1, "onsets" => {}, "velocity_sum" => {} } }
      events.each do |group, notes|
        notes.each do |event|
          bar = (event.time / bar_seconds).floor.clamp(0, bars - 1)
          row = rows.fetch(bar)
          key = group.to_s
          row["onsets"][key] = row["onsets"].fetch(key, 0) + 1
          row["velocity_sum"][key] = row["velocity_sum"].fetch(key, 0.0) + event.vel
        end
      end
      rows.each { |row| row["velocity_sum"].transform_values! { |value| value.round(3) } }
      { "form" => form || "unchanged", "planned_phases" => form ? new(form, bars: bars).plan : [],
        "bars" => rows, "listening" => "NOT_REVIEWED",
        "interpretation" => "score onset and velocity proxies; not acoustic loudness, perceived tension or beauty" }
    end
  end

  class Sequencer
    def initialize(progress:, groove:, drums:, rig:, rng:, performer:, opts: {})
      @progress = progress
      @groove = groove
      @drums = drums
      @rig = rig
      @rng = rng
      @performer = performer
      @opts = opts
    end

    # A section map can change harmony, drum grammar, active lanes and patch
    # identity without restarting the shared musical clock.
    def events
      arrangement = Array(@opts[:arrangement])
      return arranged_events(arrangement) unless arrangement.empty?
      flat_events(@opts.fetch(:bars))
    end

    private

    def flat_events(bar_count)
      loop_bars = [@progress["loop_bars"].to_i.clamp(1, 128), bar_count].min
      chord_plan = build_chord_plan(loop_bars, bar_count)
      drum_events = build_drums(bar_count, loop_bars)
      melodic = build_melodic(chord_plan, loop_bars, bar_count)
      foley = @opts[:foley] ? build_foley(chord_plan) : []
      out = { drum: drum_events }.merge(melodic).merge(foley: foley)
      apply_restored_arrangement(out)
    end

    def apply_restored_arrangement(events)
      id = @progress.fetch("id")
      events.transform_values do |lane|
        lane.select do |event|
          bar = (event.time / @groove.bar_s + 1e-8).floor
          if id == "archive-slum_village" && bar < 4
            event.lane != :bass && !(event.meta.is_a?(Hash) && event.meta["voice"] == @progress.dig("voices", "pads"))
          elsif id == "pressure-print"
            pressure_lane?(event, bar)
          else
            true
          end
        end
      end
    end

    def pressure_lane?(event, bar)
      pad = event.meta.is_a?(Hash) && event.meta["voice"] == @progress.fetch("pad")
      return !pad && !%i[open_hat soulclap snare].include?(event.lane) if bar < 4
      return event.lane == :chord || event.lane == :melody || (bar >= 28 && event.lane == :hats) if (24...32).cover?(bar)
      return event.lane != :kick if [11, 39].include?(bar)
      return %i[kick hats open_hat bass chord melody].include?(event.lane) if (56...60).cover?(bar)
      return %i[kick hats open_hat bass].include?(event.lane) || pad if bar >= 60

      true
    end

    def arranged_events(sections)
      output = { drum: [], chord: [], bass: [], melody: [], foley: [] }
      cursor_bars = 0
      sections.each do |section|
        bars = section.fetch("bars", 0).to_i
        next unless bars.positive?
        child, active = section_sequencer(section, bars)
        append_section_events(output, child.events, section, active, cursor_bars, bars)
        cursor_bars += bars
      end
      output
    end

    def section_sequencer(section, bars)
      progression = Dilla.progression_by_ref(section["progression"] || @progress.fetch("id"))
      drum_id = section["drums"]
      drums = drum_id ? Dilla.catalogue.fetch("drum_patterns").fetch(drum_id) : @drums
      active = Array(section["layers"]).map(&:to_s)
      active = %w[drums chords bass melody foley] if active.empty?
      child = self.class.new(
        progress: progression, groove: @groove, drums: drums, rig: @rig,
        rng: @rng, performer: @performer,
        opts: { bars: bars, foley: active.include?("foley"), form: @opts[:form] }
      )
      [child, active]
    end

    def append_section_events(output, rendered, section, active, cursor_bars, bars)
      lane_names = { drum: "drums", chord: "chords", bass: "bass", melody: "melody", foley: "foley" }
      rendered.each do |lane, lane_events|
        next unless active.include?(lane_names.fetch(lane))
        lane_events.each do |event|
          local_time = event.time
          event.time += cursor_bars * @groove.bar_s
          tag_section_meta(event, section, local_time, bars) if %i[chord melody].include?(lane)
          output.fetch(lane) << event
        end
      end
    end

    def tag_section_meta(event, section, local_time, bars)
      meta = event.meta.is_a?(Hash) ? event.meta.dup : {}
      meta["section"] = section["section"]
      meta["voice"] = section["voice"] if section["voice"]
      if section["morph_to"]
        progress = (local_time / [bars * @groove.bar_s, 0.001].max).clamp(0.0, 1.0)
        meta["morph_to"] = section["morph_to"]
        meta["morph_mix"] = section.fetch("morph_start", 0.0).to_f +
                            (section.fetch("morph_end", 1.0).to_f - section.fetch("morph_start", 0.0).to_f) * progress
      end
      event.meta = meta
    end

    private

    def step_time(bar, step, lane = nil)
      t = bar * @groove.bar_s + step * @groove.sixteenth_s
      t += @groove.swing_delay_s(lane) if step.to_f == step.to_i && step.to_i.odd?
      t
    end

    def drum_hit(bar, step, lane, vel)
      groove_lane = lane == "ghost" ? "ghost" : (lane == "hats" || lane == "open_hat" ? "hat" : lane)
      jitter = @groove.spread(groove_lane)
      @timing_offsets ||= {}
      offset = @timing_offsets.fetch([bar, groove_lane, step]) do
        @timing_offsets[[bar, groove_lane, step]] = @rng.jitter_ms(jitter) / 1000.0
      end
      nudge_ms = groove_lane == "soulclap" ? @groove.clap_early_ms : @groove.nudge(groove_lane)
      base = @groove.soft_quantize(step_time(bar, step, groove_lane), groove_lane)
      t = base + (nudge_ms / 1000.0) +
          (@groove.step_offset_ms(groove_lane, step) / 1000.0) + offset
      vel = (vel * (1.0 + Dilla.velocity_scale(groove_lane, bar, @rng))).clamp(0.05, 1.0)
      Event.new(t + @groove.drag_s, 0.0, lane.to_sym, nil, vel, nil)
    end

    def build_drums(bar_count, loop_bars)
      return techno_drums(bar_count) if @progress["source"] == "techno"

      events = []
      bust_bars = @drums.fetch("bust_bars", 4)
      fills = catalogue_fetch_busts
      hat_level_bias = @performer.fetch("hat_level", 0.0)
      ghost_bias = @performer.fetch("ghost_bias", 0.0)
      bar_count.times do |bar|
        is_bust = ((bar + 1) % bust_bars).zero? && bar != bar_count - 1 && bar > 1
        DRUM_LANES.each do |lane|
          steps = @drums.fetch(lane, [])
          steps.each do |entry|
            step, vel = entry
            next if is_bust && %w[kick snare].include?(lane) && lane == "kick" && step >= 8

            vel = vel * (1.0 + hat_level_bias) if lane == "hats"
            vel = (vel * (1.0 + ghost_bias)).clamp(0.05, 1.0) if lane == "ghost"
            events << drum_hit(bar, step, lane, vel)
          end
        end
        append_bust_fill(events, fills, bar) if is_bust
      end
      append_ghost_notes(events) if @groove.ghost_notes?
      events.sort_by!(&:time)
      Dilla.suppress_hat_overlap(events, @groove.sixteenth_s * 0.5)
    end

    def append_ghost_notes(events)
      ghosts = events.filter_map do |event|
        next unless %i[snare hats].include?(event.lane)

        probability = event.lane == :snare ? 0.35 : 0.18
        next unless @rng.rand < probability

        offset = @groove.sixteenth_s * (0.10 + @rng.rand * 0.12)
        lane = event.lane == :snare ? :ghost : :hats
        velocity = event.lane == :snare ? 0.15 + @rng.rand * 0.18 : 0.10 + @rng.rand * 0.10
        Event.new([event.time - offset, 0.0].max, 0.0, lane, nil, velocity, nil)
      end
      events.concat(ghosts)
    end

    def techno_drums(bar_count)
      events = []
      bar_count.times do |bar|
        @drums.each do |lane, hits|
          hits.each do |step, vel|
            events << Event.new((bar * 16 + step) * @groove.sixteenth_s, 0.0, lane.to_sym, nil, vel, nil)
          end
        end
      end
      industrial = @progress["industrial"]
      events.concat(Dilla.industrial_events(@groove, bar_count, industrial)) if industrial && industrial.fetch("weight", 1).positive?
      events.sort_by!(&:time)
      Dilla.suppress_hat_overlap(events, @groove.sixteenth_s * 0.5)
    end

    def append_bust_fill(events, fills, bar)
      fill = fills.fetch(@rng.rand(fills.length))
      fill.each do |lane, steps|
        steps.each { |entry| events << drum_hit(bar, entry[0], lane, entry[1]) }
      end
    end

    def catalogue_fetch_busts
      Dilla.catalogue.fetch("busts").fetch("fill_patterns")
    end

    def build_chord_plan(loop_bars, bar_count)
      chords = @progress["chords"]
      per_chord = @progress["bars_per_chord"]
      chord_bars = Array(@progress["chord_bars"]).map(&:to_f)
      if chord_bars.length == chords.length && chord_bars.all? { |bars| bars.finite? && bars.positive? }
        plan_chord_spans(chords, chord_bars, bar_count)
      elsif per_chord && per_chord < 1
        plan_chord_spans(chords, [1.0 / per_chord.to_f], bar_count)
      else
        plan_chord_spans(chords, [(per_chord || 1).to_f], bar_count)
      end
    end

    def plan_chord_spans(chords, spans, bar_count)
      plan = []
      idx = 0
      pos = 0.0
      while pos < bar_count
        span = [spans[idx % spans.length], bar_count - pos].min
        plan << { index: idx % chords.length, start_bar: pos, bars: span }
        idx += 1
        pos += span
      end
      plan
    end

    # Harmony rides the MPC grid itself; only the drum kit carries lane
    # nudges and loop drag. The reference corpus measures chords ~18 ms
    # ahead of the kick-anchored grid — exactly where the straight grid
    # sits once the kick is nudged late.
    def build_melodic(plan, loop_bars, bar_count)
      return techno_note_events(bar_count) if @progress["source"] == "techno"
      return piece_events(bar_count) if %w[piece archive].include?(@progress["source"])

      voicer = Voicer.new(Dilla.theory)
      parsed = @progress["chords"].map { |sym| Dilla::ChordParser.parse(sym, Dilla.theory) }
      authored = Array(@progress["browser_segments"])
      voiced = if authored.length == parsed.length
                 authored_voicings(authored)
               else
                 voicer.voice(parsed, @rng)
               end
      out = { chord: [], bass: [], melody: [] }

      plan.each do |slot|
        chord = parsed.fetch(slot[:index])
        voicing = voiced.fetch(slot[:index])
        start = slot[:start_bar] * @groove.bar_s
        dur = slot[:bars] * @groove.bar_s * 0.98
        vel = 0.6 + @rng.jitter_ms(3.0) / 100.0
        out[:chord] << Event.new(start, dur, :chord, voicing, vel, { symbol: chord[:symbol] })
        append_chord_stab(out, chord, voicing, slot, dur, vel)
        out[:bass].concat(bass_events(chord, slot, parsed, plan))
        out[:melody].concat(melody_events(chord, slot, plan))
      end
      out
    end

    # The same note rules as dilla.html, step by step, so a battle compares sound and nothing else.
    def piece_events(bar_count)
      out = { chord: [], bass: [], melody: [] }
      segments = @progress.fetch("segments")
      tick = 0
      index = 0
      while tick < bar_count * 16
        segment = segments.fetch(index % segments.length)
        following = segments.fetch((index + 1) % segments.length)
        steps = [segment.fetch("steps"), bar_count * 16 - tick].min
        piece_chords(out[:chord], segment, tick, steps)
        piece_bass(out[:bass], segment, following, tick, steps)
        tick += steps
        index += 1
      end
      piece_tune(out[:melody], bar_count * 16) unless @progress["source"] == "archive"
      out.transform_values { |events| glide_marks(events) }
    end

    # Club notes sit on the grid: short stabs, a pedal between the kicks, and
    # an acid line that slides into the sixth step of each half bar.
    def techno_note_events(bar_count)
      out = { chord: [], bass: [], melody: [] }
      grid = techno_grid
      profile = Dilla.melody_profile(@progress["melody_profile"] || "dilla")
      keys_midi = grid[:keys].map { |notes| notes&.map { |name| note_midi(name) } }
      techno_grid_events(out, grid, bar_count)
      techno_profile_events(out, profile, keys_midi, grid, bar_count) if profile
      out
    end

    def techno_grid_events(out, grid, bar_count)
      previous = nil
      (bar_count * 16).times do |tick|
        time = tick * @groove.sixteenth_s
        note = grid[:bass][tick % grid[:bass].length]
        out[:bass] << Event.new(time, @groove.sixteenth_s * 1.4, :bass, note_midi(note), 0.8, { "voice" => "club_bass" }) if note
        notes = grid[:keys][tick % grid[:keys].length]
        if notes
          keys = notes.map { |name| note_midi(name) }
          slide = @progress["voice"] == "club_acid" && tick % 8 == 5 && previous ? { "glide_from" => previous } : {}
          accent = [1, 13].include?(tick % 16) ? 0.78 : 0.62
          out[:chord] << Event.new(time, @groove.sixteenth_s * 1.3, :chord, keys, accent, {}) if keys.length > 1
          out[:melody] << Event.new(time, @groove.sixteenth_s * (@progress["voice"] == "club_acid" ? 1.8 : 1.3), :melody, keys.last, accent, slide) if keys.length == 1
          previous = keys.last
        end
        pads = grid[:pads][tick % grid[:pads].length]
        out[:chord] << Event.new(time, @groove.sixteenth_s * pads[1] * 0.97, :chord, pads[0].map { |name| note_midi(name) }, 0.26, { "voice" => @progress.fetch("pad") }) if pads
      end
    end

    def techno_profile_events(out, profile, keys_midi, grid, bar_count)
      keys_length = [grid[:keys].length, 1].max
      cycles = ((bar_count * 16).to_f / keys_length).ceil
      out[:melody].concat(
        Dilla::Melody.generate(
          profile: profile,
          keys_midi: keys_midi,
          cycles: cycles,
          step_s: @groove.sixteenth_s,
          rng: @rng
        ).map do |note|
          Event.new(note[:start], note[:dur], :melody, note[:midi], note[:vel], note[:meta])
        end
      )
    end

    def techno_grid
      return segment_grid if @progress["segments"]

      steps = @progress.fetch("steps")
      spread = ->(pairs) { Array.new(steps).tap { |row| pairs.each { |step, value| row[step] = value } } }
      keys = spread.call(@progress.fetch("keys"))
      keys *= 2 if @progress["answers"]
      Array(@progress["answers"]).each { |step, note| keys[step] ||= [note] }
      starts = @progress.fetch("pads").map(&:first)
      pads = spread.call(@progress.fetch("pads").each_with_index.map { |(step, notes), index| [step, [notes, (starts[index + 1] || steps) - step]] })
      { bass: spread.call(@progress.fetch("bass")), keys:, pads: }
    end

    def segment_grid
      grid = { bass: [], keys: [], pads: [] }
      @progress.fetch("segments").each do |segment|
        segment.fetch("steps").times do |step|
          grid[:bass] << (segment.fetch("bass") if @progress.fetch("pulse").include?(step))
          grid[:keys] << ([segment.fetch("keys").fetch(@progress.fetch("figure").fetch(step / 2))] if step.even?)
          grid[:pads] << ([segment.fetch("pads"), segment.fetch("steps")] if step.zero?)
        end
      end
      grid
    end

    def piece_chords(events, segment, tick, steps)
      voices = @progress.fetch("voices")
      span = ->(from) { (steps - from) * @groove.sixteenth_s * 0.97 }
      events << Event.new(tick * @groove.sixteenth_s, span.call(0), :chord, segment.fetch("pads").map { |note| note_midi(note) }, 0.5, { "voice" => voices.fetch("pads") })
      keys = segment.fetch("keys").map { |note| note_midi(note) }
      figure = @progress["figure"]
      unless figure
        events << Event.new(tick * @groove.sixteenth_s, span.call(0), :chord, keys, 0.6, {})
        return
      end
      (0...steps).step(2) do |step|
        events << Event.new((tick + step) * @groove.sixteenth_s, span.call(step), :chord, [keys.fetch(figure.fetch(step / 2))], 0.6, {})
      end
    end

    def piece_bass(events, segment, following, tick, steps)
      root = note_midi(segment.fetch("bass"))
      target = note_midi(following.fetch("bass"))
      lean = segment.fetch("steps") >= 16 && target != root ? target - 1 : root
      steps.times do |step|
        note = @progress["figure"] ? figured_bass(step, root) : pocket_bass(step, (tick + step) % 16, segment.fetch("steps"), root, lean)
        next unless note

        events << Event.new((tick + step) * @groove.sixteenth_s, @groove.eighth_s, :bass, note, 0.8, { "voice" => @progress.dig("voices", "bass") })
      end
    end

    def figured_bass(step, root)
      root if [0, 10].include?(step)
    end

    def pocket_bass(step, beat, length, root, lean)
      return root + 7 if beat == 7
      return root + 12 if beat == 14
      return unless (step % 4).zero? && beat != 4

      note = step == length - 4 ? lean : root
      note unless beat == 12 && note == root
    end

    def piece_tune(events, total)
      loop_steps = @progress.fetch("segments").sum { |segment| segment.fetch("steps") }
      (0...total).step(loop_steps) do |start|
        @progress.fetch("tune").each do |step, note, length|
          next if start + step >= total

          events << Event.new((start + step) * @groove.sixteenth_s, length * @groove.sixteenth_s * 0.95, :melody, note_midi(note), 0.62,
                              { "voice" => @progress.dig("voices", "tune") })
        end
      end
    end

    # A mono synth glides when the next note follows closely.
    def glide_marks(events)
      events.each_cons(2) do |before, event|
        next unless event.midi.is_a?(Integer) && event.time - (before.time + before.dur) < 0.35

        event.meta = event.meta.merge("glide_from" => before.midi)
      end
      events
    end

    def note_midi(note)
      match = /\A([A-G][#b]?)([0-8])\z/.match(note) or raise ArgumentError, "invalid authored note #{note.inspect}"
      Dilla.theory.fetch("keys").fetch(match[1]) + (match[2].to_i + 1) * 12
    end

    def authored_voicings(authored)
      authored.map do |segment|
        segment.fetch("keys").map { |note| note_midi(note) }
      end
    end

    def append_chord_stab(out, chord, voicing, slot, dur, vel)
      # Mid-slot Rhodes bounce: the second, softer rearticulation that
      # carries the Dilla comping feel. Skipped sometimes so it breathes.
      return unless slot[:bars] >= 0.9 && @rng.chance(0.65)

      stab_at = slot[:start_bar] * @groove.bar_s + @groove.beat_s * 2.5
      return unless stab_at < (slot[:start_bar] + slot[:bars]) * @groove.bar_s

      out[:chord] << Event.new(stab_at, dur * 0.42, :chord, voicing,
                               (vel * 0.58).clamp(0.1, 1.0), { symbol: chord[:symbol] })
    end

    def bass_events(chord, slot, parsed, plan)
      style = (@progress["feel"] || {}).fetch("bass", "dub")
      start_bar = slot[:start_bar]
      span_s = slot[:bars] * @groove.bar_s
      bass_pc = chord[:bass] || chord[:root]
      root_midi = bass_note_for_pc(bass_pc) # honour slash-bass inversions in the low register
      events = []
      case style
      when "dub" then dub_bass_events(events, start_bar, span_s, root_midi)
      when "walk" then walk_bass_events(events, chord, slot, parsed, start_bar, root_midi)
      when "pedal" then pedal_bass_events(events, chord, start_bar, span_s)
      when "thumb" then thumb_bass_events(events, slot, root_midi)
      end
      events
    end

    def dub_bass_events(events, start_bar, span_s, root_midi)
      t = start_bar * @groove.bar_s
      # Three hits, not two: the off-beat "and" at a third of the span is
      # the dub bounce the reference bass stems carry (~5.5 onsets/bar).
      events << Event.new(t, span_s * 0.30, :bass, root_midi, 0.85, nil)
      events << Event.new(t + span_s * 0.33, span_s * 0.24, :bass, root_midi, 0.62, nil)
      events << Event.new(t + span_s * 0.66, span_s * 0.3, :bass, root_midi, 0.7, nil)
      events << Event.new(t, span_s * 0.62, :bass, root_midi + 12, 0.3, nil) if @rng.chance(0.25)
    end

    def walk_bass_events(events, chord, slot, parsed, start_bar, root_midi)
      beats = (slot[:bars] * 4).ceil
      next_chord = parsed.fetch((slot[:index] + 1) % parsed.length) { chord }
      tones = walk_tones(chord)
      beats.times do |b|
        t = start_bar * @groove.bar_s + b * @groove.beat_s
        midi = if b.zero?
                 root_midi
               elsif b == beats - 1
                 approach(next_chord[:bass] || next_chord[:root])
               else
                 tones.fetch((b - 1) % tones.length)
               end
        events << Event.new(t, @groove.beat_s * 0.9, :bass, midi, 0.8, nil)
      end
    end

    def pedal_bass_events(events, chord, start_bar, span_s)
      pedal_pc = chord[:bass] || @progress["pedal"] || chord[:root]
      pedal_pc = Dilla.theory.fetch("keys").fetch(pedal_pc) if pedal_pc.is_a?(String)
      low = pedal_note_for_pc(pedal_pc)
      events << Event.new(start_bar * @groove.bar_s, span_s, :bass, low, 0.75, nil)
      events << Event.new(start_bar * @groove.bar_s, span_s, :bass, low + 12, 0.4, nil)
    end

    def thumb_bass_events(events, slot, root_midi)
      steps = { 0 => 0.9, 6 => 0.75, 10 => 0.85, 13 => 0.6 }
      slot[:bars].ceil.times do |b|
        steps.each do |step, vel|
          t = step_time(slot[:start_bar] + b, step)
          next unless t >= slot[:start_bar] * @groove.bar_s

          midi = step.zero? ? root_midi : [root_midi, root_midi + 12, root_midi + 7].fetch(@rng.rand(3))
          events << Event.new(t, @groove.sixteenth_s * 2.2, :bass, midi, vel * 0.85, nil)
        end
      end
    end

    # Keep every bass pitch class in the same A1..G#2 octave window.
    # The old approach-note arithmetic used a different C-based offset and
    # could lead into a semitone unrelated to the target chord.
    def bass_note_for_pc(pitch_class)
      33 + ((Integer(pitch_class) % 12 - 9) % 12)
    end

    # A walking line moves through the chord's own tones, not a blind
    # root+5/root+7 arithmetic that can leave the key. Slash-bass chords keep
    # their pedal on the first beat; the chord tones follow the chord root, not
    # the pedal.
    def walk_tones(chord)
      chord_root = bass_note_for_pc(chord[:root])
      intervals = chord.fetch(:intervals).map { |iv| iv % 12 }.uniq - [0]
      intervals = [0] if intervals.empty?
      intervals.map { |iv| chord_root + iv }
    end

    # A pedal sits in the E1..D#2 octave whatever its pitch class. The old
    # branch hardcoded E (28/40), which put every other pedal on the wrong note.
    def pedal_note_for_pc(pitch_class)
      28 + ((Integer(pitch_class) % 12 - 4) % 12)
    end

    def approach(root_pc)
      bass_note_for_pc(root_pc) - 1
    end

    MELODY_RHYTHMS = {
      "dorian_moan" => [[0, 1.5], [1.5, 0.5], [2, 1.0], [4, 2.0], [7, 1.0]],
      "sweet_soul" => [[0, 1.0], [1, 0.5], [2, 1.5], [4, 1.0], [6, 2.0]],
      "music_box" => [[0, 0.5], [0.5, 0.5], [2, 1.0], [6, 0.5], [7, 1.0]],
      "horn_stabs" => [[1, 0.5], [3, 0.5], [5, 0.5], [7, 0.5], [9, 0.5]]
    }.freeze

    # Motif repeats per loop with identical deviations: generate once per loop
    # slot and copy. Blue notes land on weak beats; strong beats hold chord
    # tones; phrases end resolving to the root or fifth.
    def melody_events(chord, slot, plan)
      style = (@progress["feel"] || {}).fetch("melody", "dorian_moan")
      motif = melody_motif
      return [] if motif.empty? && @rng.chance(0.22)

      scale = Dilla.scale_for(chord, Dilla.theory)
      root_pc = chord[:root]
      rhythm = MELODY_RHYTHMS.fetch(style)
      events = []
      last_midi = @last_melody_midi
      bass = bass_note_for_pc(chord[:bass] || chord[:root])
      @bass_motion = @last_melody_bass ? bass - @last_melody_bass : 0
      @last_melody_bass = bass
      motif_index = (slot[:start_bar].to_f * rhythm.length).round
      last_midi = render_melody_bars(events, chord, scale, root_pc, style, rhythm, motif, slot, last_midi, motif_index)
      @last_melody_midi = last_midi
      events
    end

    def melody_motif
      Array(@progress["melody_midi"]).filter_map do |note|
        value = Integer(note, exception: false)
        value if value && value.between?(48, 84)
      end
    end

    def render_melody_bars(events, chord, scale, root_pc, style, rhythm, motif, slot, last_midi, motif_index)
      base = slot[:start_bar] * @groove.bar_s
      span = slot[:bars] * @groove.bar_s
      slot[:bars].ceil.times do |bar_offset|
        rhythm.each do |step, length|
          bar = slot[:start_bar] + bar_offset
          t = step_time(bar, step.to_f, "melody")
          next unless t < base + span
          next if motif.empty? && step.to_f.positive? && @rng.chance(0.08)

          strong = (step.to_f % 4).zero?
          midi, motif_index = next_melody_midi(chord, scale, root_pc, strong, style, motif, motif_index, last_midi)
          last_midi = midi
          dur = length * @groove.sixteenth_s * 0.92
          events << Event.new(t, dur, :melody, midi, 0.62 + @rng.jitter_ms(5.0) / 100.0, nil)
          events << Event.new(t, dur, :melody, midi + 12, 0.3, nil) if style == "horn_stabs" && strong
        end
      end
      last_midi
    end

    def next_melody_midi(chord, scale, root_pc, strong, style, motif, motif_index, last_midi)
      if motif.empty?
        pick_melody_note(chord, scale, root_pc, strong, style, last_midi)
      else
        note = motif[motif_index % motif.length]
        [note, motif_index + 1]
      end
    end

    def pick_melody_note(chord, scale, root_pc, strong, _style, previous = nil)
      chord_tones = chord[:intervals].map { |interval| (root_pc + interval) % 12 }.uniq
      scale_tones = scale.map { |degree| (root_pc + degree) % 12 }.uniq
      pitch_classes = (strong || @rng.chance(0.35)) ? chord_tones : scale_tones
      candidates = (72..83).select { |midi| pitch_classes.include?(midi % 12) }
      raise ArgumentError, "no melody pitches for #{chord[:symbol]}" if candidates.empty?
      return arc_melody_note(candidates, previous) if @opts[:form] == "arc"
      return @rng.pick(candidates) unless previous

      # A sung line moves mostly by step and turns every few notes. Uniform
      # random leaps inside the octave made the old melodies sound like
      # scattered notes rather than a phrase.
      step_melody_pitch(candidates, chord_tones, previous, strong)
    end

    def step_melody_pitch(candidates, chord_tones, previous, strong)
      @melody_position = (@melody_position || 0) + 1
      @melody_direction ||= @rng.chance(0.5) ? 1 : -1
      @melody_direction *= -1 if (@melody_position % 4).zero?
      ordered = @melody_direction.positive? ? candidates.sort : candidates.sort.reverse
      if (@melody_position % 4).zero?
        phrase_tones = ordered.select { |midi| chord_tones.include?(midi % 12) }
        return @rng.pick(phrase_tones) unless phrase_tones.empty?
      end

      step_candidates = candidates.select { |midi| (midi - previous).abs.between?(1, 2) }
      forward = if @melody_direction.positive?
                  step_candidates.select { |midi| midi > previous }
                else
                  step_candidates.select { |midi| midi < previous }
                end
      chosen_steps = forward.empty? ? step_candidates : forward
      return @rng.pick(chosen_steps) if chosen_steps.any? && @rng.chance(strong ? 0.55 : 0.78)

      nearby = ordered.select { |midi| midi != previous && (midi - previous).abs <= 5 }
      return @rng.pick(nearby) unless nearby.empty?

      remaining = candidates.reject { |midi| midi == previous }
      remaining.empty? ? previous : @rng.pick(remaining)
    end

    def arc_melody_note(candidates, previous)
      @motif_anchor ||= @rng.pick(candidates)
      @motif_position ||= 0
      pitch = CompositionForm.motif_note(candidates, anchor: @motif_anchor,
                                         index: @motif_position, previous: previous, bass_motion: @bass_motion || 0)
      @motif_position += 1
      pitch
    end

    # Scale-locked upper-register FM droplets and broken arpeggio fragments.
    def build_foley(chord_plan)
      parsed = @progress["chords"].map { |symbol| Dilla::ChordParser.parse(symbol, Dilla.theory) }
      # Seven droplet slots per bar: the reference corpus measures ~9 visible
      # harmonic onsets per bar; four slots left the arrangement bare.
      positions = [[1, 0.24], [3, 0.16], [5, 0.18], [7, 0.12], [10, 0.30], [12, 0.20], [14, 0.16]]
      events = []
      chord_plan.each do |slot|
        chord = parsed.fetch(slot[:index])
        scale = Dilla.scale_for(chord, Dilla.theory)
        chord_pcs = chord[:intervals].map { |iv| (chord[:root] + iv) % 12 }
        slot[:bars].ceil.times do |bar_index|
          positions.each_with_index do |(step, level), index|
            next if index == 1 && @rng.chance(0.22)
            next if index == 3 && @rng.chance(0.3)
            next if index == 5 && @rng.chance(0.2)
            next if index == 6 && @rng.chance(0.25)
            pool = index.even? ? chord_pcs : scale.map { |degree| (chord[:root] + degree) % 12 }
            midi = 84 + pool.fetch(@rng.rand(pool.length))
            at = (slot[:start_bar] + bar_index) * @groove.bar_s + step * @groove.sixteenth_s
            at += @groove.swing_delay_s("hat") if step.odd?
            next if at >= (slot[:start_bar] + slot[:bars]) * @groove.bar_s
            events << Event.new(at, 0.06 + @rng.rand * 0.13, :foley, midi, level * (0.75 + @rng.rand * 0.45), { "synth" => "fm_glass" })
          end
        end
      end
      events
    end
  end

  DRUM_LANES = %w[kick snare ghost hats ride perc open_hat soulclap].freeze
end

module Dilla
  # audio core

  # 65536-entry sine table with linear interpolation: notes render through
  # table lookup, which keeps a full stereo mixdown inside Ruby's comfort.
  SINE = Array.new(65_536) { |i| Math.sin(2.0 * Math::PI * i / 65_536) }.freeze

  def self.sine(phase)
    pos = phase.to_i & 65_535
    f = pos.floor
    frac = pos - f
    a = SINE[f]
    b = SINE[(f + 1) & 65_535]
    a + (b - a) * frac
  end

  # Shared noise stream buffer: one deterministic stream, random entry points.
  # Fixed-seed noise stream: every process sees the same noise, so a seeded
  # render reproduces exactly across runs. One Random, sequential draws —
  # Random.new(seed).rand *per sample* answered the same first float 262,144
  # times, a constant array that read as silence and cost 8s of boot.
  noise_stream = Random.new(0xD11A)
  NOISE = Array.new(262_144) { noise_stream.rand * 2.0 - 1.0 }.freeze

  class Stereo
    attr_accessor :l, :r

    def initialize(n)
      @l = Array.new(n, 0.0)
      @r = Array.new(n, 0.0)
    end

    def add_mono!(start, samples, level_l, level_r)
      n = @l.length
      i = 0
      lim = samples.length
      while i < lim
        idx = start + i
        if idx >= 0 && idx < n
          v = samples[i]
          @l[idx] += v * level_l
          @r[idx] += v * level_r
        end
        i += 1
      end
    end
  end

  module_function

  # Exponential-decay tone with attack; partials as [freq_ratio, amp, decay_scale].
  def render_tone(len, freq, vel, env: { attack: 0.008, decay: 1.2, sustain: 0.0 }, partials: [], lp: nil)
    out = Array.new(len, 0.0)
    attack = [(env[:attack] * SAMPLE_RATE).to_i, 1].max
    decay_coef = Math.exp(-1.0 / (env[:decay] * SAMPLE_RATE))
    sustain = env[:sustain]
    phase = 0.0
    lp_state = nil
    lp_coef = lp ? Math.exp(-2.0 * Math::PI * lp / SAMPLE_RATE) : nil
    inc = freq.to_f * 65_536 / SAMPLE_RATE
    i = 0
    while i < len
      env_val = tone_envelope_value(i, attack, sustain, decay_coef)
      s = tone_partial_sum(phase, partials, decay_coef, i, attack) * env_val * vel
      if lp_coef
        lp_state = lp_state.nil? ? s : lp_state + (s - lp_state) * (1.0 - lp_coef)
        s = lp_state
      end
      out[i] = s
      phase += inc
      i += 1
    end
    out
  end

  def tone_envelope_value(i, attack, sustain, decay_coef)
    if i < attack
      i.to_f / attack
    else
      sustain + (1.0 - sustain) * (decay_coef**(i - attack))
    end
  end

  def tone_partial_sum(phase, partials, decay_coef, i, attack)
    s = 0.0
    partials.each do |ratio, amp, dscale|
      pphase = (phase * ratio) % 65_536
      s += Dilla.sine(pphase.round) * amp * (decay_coef**((i - attack) * dscale))
    end
    s
  end

  # instruments

  class Instruments
    def initialize(kit, voice, theory)
      @kit = kit
      @voice = voice
      @theory = theory
    end

    # Rhodes-style FM electric piano: sine carrier, tine partial at 4x that
    # dies fast, modulated brightness by velocity, optional tremolo.
    def rhodes(midi, vel, dur_s)
      f = midi_hz(midi)
      bright = @voice["brightness"].to_f
      len = (dur_s * SAMPLE_RATE).to_i + 1
      decay = @voice["decay"].to_f
      tine_amp = 0.22 * bright
      body_amp = 0.9 * vel
      trem = @voice["tremolo"].to_f
      trem_samples = (4.6 * SAMPLE_RATE).to_i
      out = Dilla.render_tone(
        len, f, body_amp,
        env: { attack: 0.012, decay: decay, sustain: 0.12 },
        partials: [[1.0, 1.0, 1.0], [2.0, 0.18 + 0.3 * bright, 0.6], [4.0, tine_amp, 0.12], [6.97, 0.05 * bright, 0.1]],
        lp: 2600 + 5200 * bright * vel
      )
      if trem.positive?
        i = 0
        depth = 0.5 * trem
        while i < len
          lfo = 1.0 - depth + depth * (1.0 + Math.sin(2.0 * Math::PI * i / trem_samples)) * 0.5
          out[i] *= lfo
          i += 1
        end
      end
      soft_clip(out)
    end

    def pad(midi, vel, dur_s)
      f = midi_hz(midi)
      len = (dur_s * SAMPLE_RATE).to_i + 1
      partials = [1.0, 2.0, 3.0, 4.0, 5.0, 6.0].map.with_index { |h, idx| [h, (0.9**idx) * 0.5, 1.0] }
      out = Dilla.render_tone(
        len, f, 0.5 * vel,
        env: { attack: @voice["attack"].to_f, decay: @voice["decay"].to_f, sustain: 0.55 },
        partials: partials,
        lp: 1400 + 2600 * @voice["brightness"].to_f
      )
      # Two-voice detune chorus inside the pad: cheap width without haas smear.
      out2 = Dilla.render_tone(
        len, f * 1.003, 0.5 * vel,
        env: { attack: @voice["attack"].to_f * 1.4, decay: @voice["decay"].to_f, sustain: 0.55 },
        partials: partials,
        lp: 1200 + 2400 * @voice["brightness"].to_f
      )
      i = 0
      while i < len
        out[i] = 0.6 * out[i] + 0.4 * out2[i]
        i += 1
      end
      soft_clip(out)
    end

    def musicbox(midi, vel, dur_s)
      f = midi_hz(midi)
      len = (dur_s * SAMPLE_RATE).to_i + 1
      out = Dilla.render_tone(
        len, f, 0.8 * vel,
        env: { attack: 0.002, decay: @voice["decay"].to_f, sustain: 0.0 },
        partials: [[1.0, 1.0, 1.0], [3.01, 0.4, 0.35], [5.4, 0.12, 0.15]],
        lp: 6500
      )
      soft_clip(out)
    end

    def organ(midi, vel, dur_s)
      f = midi_hz(midi)
      len = (dur_s * SAMPLE_RATE).to_i + 1
      out = Dilla.render_tone(
        len, f, 0.6 * vel,
        env: { attack: 0.01, decay: @voice["decay"].to_f, sustain: 0.8 },
        partials: [[0.5, 0.35, 1.0], [1.0, 1.0, 1.0], [2.0, 0.5, 1.0], [3.0, 0.25, 1.0], [4.0, 0.2, 1.0], [8.0, 0.1, 1.0]],
        lp: 4200
      )
      soft_clip(out)
    end

    def prophet(midi, vel, dur_s)
      f=midi_hz(midi); len=(dur_s*SAMPLE_RATE).to_i+1
      partials=[[1.0,0.78,1.0],[2.0,0.31,0.9],[3.0,0.18,0.75],[4.0,0.10,0.62],[5.0,0.045,0.5]]
      a=Dilla.render_tone(len,f,0.58*vel,env:{attack:@voice.fetch("attack",0.025),decay:@voice.fetch("decay",3.8).to_f,sustain:0.36},partials:partials,lp:1700+4400*@voice.fetch("brightness",0.5).to_f)
      b=Dilla.render_tone(len,f*1.0032,0.42*vel,env:{attack:@voice.fetch("attack",0.035),decay:@voice.fetch("decay",3.8).to_f,sustain:0.32},partials:partials,lp:1500+4100*@voice.fetch("brightness",0.5).to_f)
      len.times { |i| a[i]=a[i]*0.62+b[i]*0.38 }; soft_clip(a)
    end

    def juno(midi, vel, dur_s)
      f=midi_hz(midi); len=(dur_s*SAMPLE_RATE).to_i+1
      partials=[[1.0,0.62,1.0],[2.0,0.28,0.85],[3.0,0.18,0.7],[4.0,0.10,0.55],[5.0,0.05,0.4]]
      a=Dilla.render_tone(len,f,0.56*vel,env:{attack:0.18,decay:@voice.fetch("decay",6.5).to_f,sustain:0.58},partials:partials,lp:1100+3300*@voice.fetch("brightness",0.4).to_f)
      b=Dilla.render_tone(len,f*1.006,0.44*vel,env:{attack:0.22,decay:@voice.fetch("decay",6.5).to_f,sustain:0.55},partials:partials,lp:1000+3000*@voice.fetch("brightness",0.4).to_f)
      depth=@voice.fetch("ensemble",0.08).to_f; rate=@voice.fetch("ensemble_rate",0.23).to_f
      len.times { |i| a[i]=(a[i]*0.56+b[i]*0.44)*(1.0-depth*(0.5-0.5*Math.sin(2.0*Math::PI*rate*i/SAMPLE_RATE))) }
      soft_clip(a)
    end

    def minimoog(midi, vel, dur_s)
      f=midi_hz(midi); len=(dur_s*SAMPLE_RATE).to_i+1
      partials=[[1.0,0.95,1.0],[2.0,0.38,0.82],[3.0,0.22,0.68],[4.0,0.13,0.5],[5.0,0.075,0.36],[6.0,0.035,0.25]]
      out=Dilla.render_tone(len,f,0.78*vel,env:{attack:0.004,decay:@voice.fetch("decay",1.1).to_f,sustain:0.18},partials:partials,lp:@voice.fetch("cutoff",2400).to_f)
      soft_clip(out,1.2)
    end

    def wurlitzer(midi, vel, dur_s)
      f=midi_hz(midi); len=(dur_s*SAMPLE_RATE).to_i+1
      out=Dilla.render_tone(len,f,0.84*vel,env:{attack:0.004,decay:@voice.fetch("decay",1.65).to_f,sustain:0.07},
        partials:[[1.0,1.0,1.0],[2.01,0.25,0.42],[3.96,0.12,0.24],[6.13,0.04,0.12]],lp:3300+1800*@voice.fetch("brightness",0.45).to_f)
      soft_clip(out)
    end

    def fm_glass(midi, vel, dur_s)
      f=midi_hz(midi); len=(dur_s*SAMPLE_RATE).to_i+1
      ratio=@voice.fetch("fm_ratio",2.71).to_f; index=@voice.fetch("fm_index",4.0).to_f
      mod_phase=0.0; car_phase=0.0; mod_inc=f*ratio*65_536.0/SAMPLE_RATE; car_inc=f*65_536.0/SAMPLE_RATE
      decay=Math.exp(-1.0/(@voice.fetch("decay",0.8).to_f.clamp(0.05,10.0)*SAMPLE_RATE))
      out=Array.new(len,0.0)
      len.times do |i|
        phase=car_phase+Math.sin(mod_phase)*index*65_536.0/(2.0*Math::PI)
        out[i]=Dilla.sine(phase.round)*(decay**i)*vel
        mod_phase+=mod_inc; car_phase+=car_inc
      end
      soft_clip(out,1.02)
    end

    def chord_note(midi, vel, dur_s)
      case @voice["type"]
      when "rhodes" then rhodes(midi, vel, dur_s)
      when "pad" then pad(midi, vel, dur_s)
      when "musicbox" then musicbox(midi, vel, dur_s)
      when "prophet" then prophet(midi, vel, dur_s)
      when "juno" then juno(midi, vel, dur_s)
      when "minimoog" then minimoog(midi, vel, dur_s)
      when "wurlitzer" then wurlitzer(midi, vel, dur_s)
      when "fm" then fm_glass(midi, vel, dur_s)
      when "ladder", "analog" then subtractive(midi, vel, dur_s)
      else organ(midi, vel, dur_s)
      end
    end

    # The analogue voice dilla.html plays, from the same numbers: layered
    # oscillators into two resonant low-passes, with glide, vibrato and drive.
    def subtractive(midi, vel, dur_s)
      target = midi_hz(midi)
      origin = @voice["glide_from"] ? midi_hz(@voice["glide_from"]) : target
      glide = [@voice.fetch("glide", 0.0).to_f, dur_s * 0.6].min
      release = @voice.fetch("release").to_f
      out = Array.new(((dur_s + release) * SAMPLE_RATE).to_i + 1, 0.0)
      layers = @voice.fetch("layers").map { |wave, ratio, level, cents| [wave, ratio * 2.0**(cents / 1200.0), level, 0.0] }
      stages = [0.54, @voice.fetch("resonance").to_f].map { |decibels| [10.0**(decibels / 20.0), 0.0, 0.0] }
      stages.shift if @voice["type"] == "analog"
      drive = @voice.fetch("drive", 1.0).to_f
      coefficients = nil
      frequency = target
      out.length.times do |i|
        seconds = i.to_f / SAMPLE_RATE
        if (i % 32).zero?
          frequency, coefficients = control_update(target, origin, glide, seconds, vel, stages)
        end
        sample = Math.tanh(oscillator_sum(layers, frequency) * drive) / Math.tanh(drive)
        sample = filter_chain(stages, coefficients, sample)
        out[i] = sample * amp_envelope(seconds, dur_s, release) * vel * @voice.fetch("level").to_f
      end
      out
    end

    # The control-rate phase runs every 32 samples: glide/sway pitch and the
    # per-stage lowpass coefficients are re-derived from the current velocity.
    def control_update(target, origin, glide, seconds, vel, stages)
      frequency = seconds < glide ? origin * (target / origin)**(seconds / glide) : target
      frequency *= 2.0**(@voice.fetch("sway", 0).to_f * Math.sin(2.0 * Math::PI * @voice.fetch("swayRate", 0).to_f * seconds) / 1200.0)
      cutoff = filter_cutoff(target, vel, seconds)
      coefficients = stages.map { |stage| lowpass_coefficients(cutoff, stage[0]) }
      [frequency, coefficients]
    end

    def filter_chain(stages, coefficients, sample)
      stages.each_with_index do |stage, n|
        b0, b1, a1, a2 = coefficients[n]
        filtered = b0 * sample + stage[1]
        stage[1] = b1 * sample - a1 * filtered + stage[2]
        stage[2] = b0 * sample - a2 * filtered
        sample = filtered
      end
      sample
    end

    def oscillator_sum(layers, frequency)
      layers.sum do |layer|
        step = frequency * layer[1] / SAMPLE_RATE
        phase = layer[3]
        layer[3] = (phase + step) % 1.0
        value = case layer[0]
                when "sine" then Math.sin(2.0 * Math::PI * phase)
               when "triangle" then 4.0 * (phase - 0.5).abs - 1.0
                when "square" then (phase < 0.5 ? 1.0 : -1.0) + edge(phase, step) - edge((phase + 0.5) % 1.0, step)
                else 2.0 * phase - 1.0 - edge(phase, step)
                end
        value * layer[2]
      end
    end

    # PolyBLEP: rounds the jump in a saw or square so it does not alias.
    def edge(phase, step)
      if phase < step
        x = phase / step
        2.0 * x - x * x - 1.0
      elsif phase > 1.0 - step
        x = (phase - 1.0) / step
        x * x + 2.0 * x + 1.0
      else
        0.0
      end
    end

    def filter_cutoff(target, vel, seconds)
      if @voice["type"] == "analog"
        rest = @voice.fetch("cutoff") { 900.0 + @voice.fetch("brightness").to_f * 8400.0 }
        return rest unless @voice["swell"]
        return rest * (0.4 + 0.6 * seconds / 0.9) if seconds < 0.9

        return rest * (1.0 - 0.4 * [(seconds - 0.9) / 2.3, 1.0].min)
      end
      rest = [@voice.fetch("floor").to_f, target * @voice.fetch("hold").to_f].max
      top = [9000.0, rest + @voice.fetch("lift", 0).to_f + target * @voice.fetch("sweep").to_f * (0.5 + vel * 0.5)].min
      opening = @voice.fetch("attack").to_f * 1.5
      return rest + (top - rest) * seconds / opening if seconds < opening

      top * (rest / top)**[(seconds - opening) / @voice.fetch("decay").to_f, 1.0].min
    end

    def amp_envelope(seconds, dur_s, release)
      attack = [@voice.fetch("attack").to_f, dur_s * 0.65].min
      return seconds / attack if seconds < attack

      sustain = @voice.fetch("sustain").to_f
      held = [dur_s, attack + 0.01].max
      fall = @voice["type"] == "analog" ? @voice.fetch("decay").to_f * 0.35 : held - attack
      level = 1.0 - (1.0 - sustain) * [([seconds, held].min - attack) / [fall, 0.01].max, 1.0].min
      seconds < held ? level : level * [1.0 - (seconds - held) / release, 0.0].max
    end

    def lowpass_coefficients(cutoff, quality)
      omega = 2.0 * Math::PI * cutoff / SAMPLE_RATE
      alpha = Math.sin(omega) / (2.0 * quality)
      cosine = Math.cos(omega)
      scale = 1.0 / (1.0 + alpha)
      [(1.0 - cosine) * 0.5 * scale, (1.0 - cosine) * scale, -2.0 * cosine * scale, (1.0 - alpha) * scale]
    end

    def morph_note(midi, vel, dur_s, target_voice, amount)
      source=chord_note(midi,vel,dur_s)
      target=self.class.new(@kit,target_voice,@theory).chord_note(midi,vel,dur_s)
      mix=amount.to_f.clamp(0.0,1.0); length=[source.length,target.length].max
      Array.new(length) { |i| (source[i] || 0.0)*(1.0-mix)+(target[i] || 0.0)*mix }
    end

    # Fingered electric bass: fundamentals plus a bit of 2nd/3rd harmonic,
    # plucked envelope, low-passed, gentle saturation.
    def bass(midi, vel, dur_s)
      f = midi_hz(midi)
      len = (dur_s * SAMPLE_RATE).to_i + 1
      out = Dilla.render_tone(
        len, f, 1.3 * vel,
        env: { attack: 0.005, decay: [dur_s * 0.9, 0.5].max, sustain: 0.3 },
        # Reference bass stems measure ~93% low share but a ~660 Hz centroid:
        # the fundamentals dominate, yet the 2nd-4th harmonics are clearly
        # audible. The old near-sine tone measured a ~320 Hz centroid.
        partials: [[1.0, 1.0, 1.0], [2.0, 0.45, 0.65], [3.0, 0.34, 0.5], [4.0, 0.18, 0.35]],
        lp: 1150
      )
      soft_clip(out, 1.35)
    end

    def midi_hz(midi)
      440.0 * (2.0**((midi - 69) / 12.0))
    end

    def soft_clip(buffer, drive = 1.1)
      i = 0
      n = buffer.length
      while i < n
        x = buffer[i] * drive
        buffer[i] = x / (1.0 + x.abs) * 1.4 if x.abs > 0.2
        i += 1
      end
      buffer
    end
  end
end

module Dilla
  # drums

  class DrumKit
    def initialize(kit, rng: Random.new)
      @kit = kit
      @rng = rng
    end

    # SP-12 style kick: pitch drops fast into the forties, click transient on
    # top, tanh saturation, 12-bit quantize. The 40 Hz sub layer is rendered
    # separately by the sequencer so it can gate against the mix.
    def kick(vel)
      params = kick_parameters(vel)
      out = Array.new(params[:len], 0.0)
      synth_kick_samples(out, vel, params)
      tone_shape!(out, params[:tone] * (0.88 + 0.22 * vel), 5200)
      crush!(out, @kit["kick"]["crush"])
      out
    end

    def kick_parameters(vel)
      # Analog tuning and decay move a few cents and a few percent per stroke.
      # Identical repeats are the sampler tell; the drift is seeded, so the
      # same seed still renders the same take.
      tune = @kit["kick"]["tune"].to_f + (@rng.rand * 2.0 - 1.0) * 0.035
      decay = @kit["kick"]["decay"].to_f * (0.94 + @rng.rand * 0.12)
      {
        tone: @kit["kick"]["tone"].to_f,
        base: 52.0 * (2.0**(tune / 12.0)),
        len: (decay * SAMPLE_RATE).to_i + 1,
        attack: 24,
        drop_coef: Math.exp(-1.0 / ((0.045 * (0.90 + @rng.rand * 0.20)) * SAMPLE_RATE)),
        decay_coef: Math.exp(-1.0 / (decay * 0.38 * SAMPLE_RATE)),
        fm_ratio: @kit["kick"].fetch("fm_ratio", 2.37).to_f,
        fm_index: @kit["kick"].fetch("fm_index", 3.7).to_f,
        fm_decay: Math.exp(-1.0 / (@kit["kick"].fetch("fm_decay", 0.018).to_f.clamp(0.002, 0.2) * SAMPLE_RATE)),
        click_len: (0.004 * SAMPLE_RATE).to_i,
        click_gain: 0.10 + 0.10 * vel
      }
    end

    def synth_kick_samples(out, vel, p)
      base, attack, drop_coef, decay_coef = p[:base], p[:attack], p[:drop_coef], p[:decay_coef]
      fm_ratio, fm_index, fm_decay = p[:fm_ratio], p[:fm_index], p[:fm_decay]
      click_len, click_gain = p[:click_len], p[:click_gain]
      freq = base * 2.6
      len = out.length
      phase = 0.0
      mod_phase = 0.0
      i = 0
      while i < len
        env = i < attack ? i / attack.to_f : decay_coef**(i - attack)
        f = base + (freq - base) * drop_coef**i
        phase += f * 65_536 / SAMPLE_RATE
        mod_phase += f * fm_ratio * 65_536 / SAMPLE_RATE
        index = fm_index * (fm_decay**i) + 0.10
        modulated_phase = phase + Math.sin(mod_phase) * index * 65_536.0 / (2.0 * Math::PI)
        s = Dilla.sine(modulated_phase.round)
        s = Math.tanh(s * 1.6) * 0.85
        s += NOISE[(i * 7 + 11) % NOISE.length] * (i < click_len ? click_gain * (1.0 - i / click_len.to_f) : 0.0)
        out[i] = s * env * vel * 0.95
        i += 1
      end
    end

    def snare(vel)
      p = snare_parameters(vel)
      out = Array.new(p[:len], 0.0)
      synth_snare_samples(out, vel, p)
      highpass!(out, 320.0)
      tone_shape!(out, p[:tone] * (0.88 + 0.14 * vel), 4600)
      crush!(out, @kit["snare"]["crush"])
      out
    end

    def snare_parameters(vel)
      tune = @kit["snare"]["tune"].to_f + (@rng.rand * 2.0 - 1.0) * 0.04
      decay = @kit["snare"]["decay"].to_f * (0.92 + @rng.rand * 0.16)
      {
        tone: @kit["snare"]["tone"].to_f,
        len: (decay * SAMPLE_RATE * 1.6).to_i + 1,
        body_f: 186.0 * (2.0**(tune / 12.0)),
        noise_decay: Math.exp(-1.0 / (decay * 0.30 * SAMPLE_RATE)),
        body_decay: Math.exp(-1.0 / (0.075 * SAMPLE_RATE)),
        fm_ratio: @kit["snare"].fetch("fm_ratio", 2.82).to_f,
        fm_index: @kit["snare"].fetch("fm_index", 2.4).to_f,
        fm_decay: Math.exp(-1.0 / (@kit["snare"].fetch("fm_decay", 0.023).to_f.clamp(0.002, 0.2) * SAMPLE_RATE)),
        # The stick crack follows velocity: ghosts stay soft, accents spit.
        crack_gain: 0.32 + 0.25 * vel,
        off: @rng.rand(NOISE.length / 2)
      }
    end

    def synth_snare_samples(out, vel, p)
      body_f, noise_decay, body_decay = p[:body_f], p[:noise_decay], p[:body_decay]
      fm_ratio, fm_index, fm_decay, off = p[:fm_ratio], p[:fm_index], p[:fm_decay], p[:off]
      len = out.length
      phase = 0.0
      mod_phase = 0.0
      i = 0
      while i < len
        env_n = noise_decay**i
        env_b = body_decay**i
        noise = NOISE[(i + off) % NOISE.length] * env_n
        phase += body_f * 65_536 / SAMPLE_RATE
        mod_phase += body_f * fm_ratio * 65_536 / SAMPLE_RATE
        index = fm_index * (fm_decay**i) + 0.08
        modulated_phase = phase + Math.sin(mod_phase) * index * 65_536.0 / (2.0 * Math::PI)
        body = Dilla.sine(modulated_phase.round) * env_b
        crack = i < 90 ? NOISE[(i * 3 + off) % NOISE.length] * (1.0 - i / 90.0) * p[:crack_gain] : 0.0
        out[i] = (noise * (0.42 + 0.3 * p[:tone]) + body * 0.55 + crack) * vel
        i += 1
      end
    end

    def hat(vel, open: false)
      p = hat_parameters(vel, open: open)
      out = Array.new(p[:len], 0.0)
      synth_hat_samples(out, vel, p)
      highpass!(out, 6200.0)
      highpass!(out, 4200.0)
      # Reference stems sit dark: hats carry almost nothing above ~4 kHz on
      # the records this engine imitates, so a gentle post-highpass shelf
      # keeps the tick but loses the fizz. Harder strokes stay a touch
      # brighter than ghost strokes.
      tone_shape!(out, 0.14 + 0.04 * vel, 8600)
      tone_shape!(out, 0.5, 8600)
      crush!(out, @kit["hat"]["crush"])
      scale = open ? @kit["openhat"]["level"].to_f : @kit["hat"]["level"].to_f
      out.each_with_index { |v, idx| out[idx] = v * scale * 2.2 }
      out
    end

    def hat_parameters(vel, open: false)
      decay = open ? @kit["openhat"]["decay"].to_f * (0.94 + @rng.rand * 0.12) : @kit["hat"]["decay"].to_f * (0.7 + 0.6 * vel)
      {
        len: (decay * SAMPLE_RATE).to_i + 1,
        decay_coef: Math.exp(-1.0 / (decay * 0.32 * SAMPLE_RATE)),
        fm_ratio: @kit["hat"].fetch("fm_ratio", 1.414).to_f,
        fm_index: @kit["hat"].fetch("fm_index", 1.2).to_f,
        fm_decay: Math.exp(-1.0 / (@kit["hat"].fetch("fm_decay", 0.0045).to_f.clamp(0.001, 0.1) * SAMPLE_RATE)),
        operator_hz: [5_700.0, 7_150.0, 8_660.0, 10_430.0],
        # Every stroke tilts the metallic cluster and its noise bed differently;
        # identical repeats are the sampler tell, not the drum machine.
        operator_weights: [0.34, 0.28, 0.22, 0.16].rotate(@rng.rand(4)),
        noise_gain: 0.62 + @rng.rand * 0.10,
        metal_gain: 0.18 - @rng.rand * 0.06,
        tick_len: (0.0007 * SAMPLE_RATE).to_i,
        tick_gain: 0.04 + 0.08 * vel,
        off: @rng.rand(NOISE.length / 2),
        speed: 0.97 + @rng.rand * 0.06
      }
    end

    def synth_hat_samples(out, vel, p)
      decay_coef, fm_ratio, fm_index, fm_decay = p[:decay_coef], p[:fm_ratio], p[:fm_index], p[:fm_decay]
      operator_hz, operator_weights = p[:operator_hz], p[:operator_weights]
      noise_gain, metal_gain, tick_len, tick_gain = p[:noise_gain], p[:metal_gain], p[:tick_len], p[:tick_gain]
      off, speed = p[:off], p[:speed]
      carrier_phases = Array.new(operator_hz.length, 0.0)
      modulator_phases = Array.new(operator_hz.length, 0.0)
      len = out.length
      i = 0
      while i < len
        noise = NOISE[((i * speed).floor + off) % NOISE.length]
        metallic = 0.0
        operator_hz.each_with_index do |hz, operator|
          carrier_phases[operator] += hz * 65_536 / SAMPLE_RATE
          modulator_phases[operator] += hz * fm_ratio * 65_536 / SAMPLE_RATE
          index = fm_index * (fm_decay**i) * (1.0 + operator * 0.12)
          phase = carrier_phases[operator] +
                  Math.sin(modulator_phases[operator]) * index * 65_536.0 / (2.0 * Math::PI)
          metallic += Dilla.sine(phase.round) * operator_weights[operator]
        end
        tick = i < tick_len ? noise * (1.0 - i / tick_len.to_f) * tick_gain : 0.0
        out[i] = (noise * noise_gain + metallic * metal_gain + tick) * (decay_coef**i) * vel
        i += 1
      end
    end

    def ride(vel)
      decay = @kit["ride"]["decay"].to_f
      len = (decay * SAMPLE_RATE).to_i + 1
      out = Array.new(len, 0.0)
      decay_coef = Math.exp(-1.0 / (decay * 0.3 * SAMPLE_RATE))
      off = @rng.rand(NOISE.length / 2)
      i = 0
      while i < len
        s = NOISE[(i + off) % NOISE.length]
        ping = Dilla.sine((2.0 * Math::PI * 990 * i / SAMPLE_RATE).round & 65_535) * 0.12
        out[i] = (s * 0.5 + ping) * (decay_coef**i) * vel
        i += 1
      end
      highpass!(out, 3400.0)
      tone_shape!(out, 0.35, 4200)
      out.each_with_index { |v, idx| out[idx] = v * @kit["ride"]["level"].to_f * 2.0 }
      out
    end

    def soulclap(vel)
      len = (0.18 * SAMPLE_RATE).to_i
      out = Array.new(len, 0.0)
      # Hands never land in exactly the same place twice: jitter each burst and
      # let the trailing bursts vary in weight, so a repeated clap breathes.
      offsets = [0, 11, 27, 43].map { |offset| offset + @rng.rand(4) }
      [0.014, 0.021, 0.028, 0.036].each_with_index do |base_duration, burst|
        offset = offsets[burst]
        duration = (base_duration * (0.88 + @rng.rand * 0.24) * SAMPLE_RATE).to_i
        pole = Math.exp(-2.0 * Math::PI * (1800.0 + burst * 520.0) / SAMPLE_RATE)
        state = 0.0
        duration.times do |j|
          index = offset + j
          break if index >= len
          noise = NOISE[(index * 13 + burst * 997) % NOISE.length]
          state += (noise - state) * (1.0 - pole)
          out[index] += state * Math.exp(-j.to_f / (duration * 0.32)) *
                        (1.0 - burst * 0.13) * (0.85 + @rng.rand * 0.30)
        end
      end
      crush!(out, @kit.dig("snare", "crush") || 12)
      out.map! { |sample| sample * vel * 0.42 }
    end

    def perc(vel)
      decay = @kit["perc"]["decay"].to_f * (0.85 + @rng.rand * 0.30)
      len = (decay * SAMPLE_RATE * 2).to_i + 1
      out = Array.new(len, 0.0)
      decay_coef = Math.exp(-1.0 / (decay * 0.4 * SAMPLE_RATE))
      attack = (0.008 * SAMPLE_RATE).to_i
      off = @rng.rand(NOISE.length / 2)
      i = 0
      while i < len
        env = (i < attack ? i / attack.to_f : 1.0) * (decay_coef**i)
        out[i] = NOISE[(i + off) % NOISE.length] * env * vel
        i += 1
      end
      bandpass_ish!(out, 3200.0 * (2.0**((@rng.rand * 2.0 - 1.0) * 2.0 / 12.0)), 0.6)
      out.each_with_index { |v, idx| out[idx] = v * @kit["perc"]["level"].to_f * 2.0 }
      out
    end

    # The 40 Hz sub: kick-gated sine with a short gate and release, exactly the
    # production-dna mix note ("40Hz oscillator triggered by kick").
    def sub(vel)
      hold = (0.045 * SAMPLE_RATE).to_i
      release = (0.12 * SAMPLE_RATE).to_i
      attack = (0.008 * SAMPLE_RATE).to_i
      len = hold + release
      out = Array.new(len, 0.0)
      f = 40.0 * (2.0**(@kit["sub"]["tune"].to_f / 12.0))
      inc = f * 65_536 / SAMPLE_RATE
      phase = 0
      i = 0
      while i < len
        # Fast 8 ms attack: the sub must hit WITH the kick, not trail it —
        # a slow ramp smears the low-band transient and shifts the whole
        # pocket measurement.
        env = if i < attack
                i.to_f / attack
              elsif i < hold
                1.0
              else
                1.0 - (i - hold).to_f / release
              end
        out[i] = Dilla.sine(phase) * env * env * vel
        phase += inc
        i += 1
      end
      out.each_with_index { |v, idx| out[idx] = v * @kit["sub"]["level"].to_f }
      out
    end

    # per-hit shaping helpers

    def tone_shape!(buffer, tone, ceiling)
      lp = 1400.0 + (ceiling - 1400.0) * tone
      one_pole_lp!(buffer, lp)
    end

    def one_pole_lp!(buffer, hz)
      coef = Math.exp(-2.0 * Math::PI * hz / SAMPLE_RATE)
      state = 0.0
      i = 0
      n = buffer.length
      while i < n
        state += (buffer[i] - state) * (1.0 - coef)
        buffer[i] = state
        i += 1
      end
    end

    def highpass!(buffer, hz)
      lp = buffer.dup
      one_pole_lp!(lp, hz)
      i = 0
      n = buffer.length
      while i < n
        buffer[i] -= lp[i]
        i += 1
      end
    end

    def bandpass_ish!(buffer, center, width_q)
      low = buffer.dup
      one_pole_lp!(low, center)
      high = low.dup
      one_pole_lp!(high, center * (1.0 - width_q * 0.5))
      i = 0
      n = buffer.length
      while i < n
        buffer[i] = low[i] - high[i]
        i += 1
      end
    end

    # SP-1200 grit: 12-bit quantize per hit.
    def crush!(buffer, bits)
      return buffer unless bits && bits < 16

      levels = (2.0**(bits - 1))
      i = 0
      n = buffer.length
      while i < n
        buffer[i] = (buffer[i] * levels).round / levels
        i += 1
      end
      buffer
    end
  end

  # sample flip

  # Operator-supplied loop chopping: decode ≤24 s through local ffmpeg,
  # estimate each slice's pitch classes, pick chord-aware chops, and mix them
  # under the phrase starts before the final tape stage.
  module SampleFlip
    DEFAULT_VOL = 0.42
    DEFAULT_WEIGHT = 0.6
    DEFAULT_SLICES = 8
    MAX_SECONDS = 24.0
    FIGURES = [
      [0, 6, 11],
      [0, 3, 8],
      [0, 8],
      [0, 6, 8, 14],
      [3, 8, 11],
      [0, 7, 10]
    ].freeze
    REST_CHANCE = 0.22
    REVERSE_CHANCE = 0.30
    VOCAL_CHANCE = 0.40
    MOTIF_BARS = 2
    DEGREE_FLOOR = -2
    DEGREE_CEILING = 4
    MAX_SHIFT_SEMITONES = 4
    MAX_VOCAL_SHIFT = 2

    module_function

    def decode(source)
      raw = Tempfile.new(["dilla_sample", ".raw"])
      cmd = ["ffmpeg", "-hide_banner", "-loglevel", "error", "-y",
             "-i", source, "-t", MAX_SECONDS.to_s,
             "-ac", "1", "-ar", SAMPLE_RATE.to_s, "-f", "f32le", raw.path]
      out, err, status = Studio::Subprocess.capture3(*cmd, timeout: 300)
      unless status.success?
        warn "dilla sample-flip: ffmpeg could not decode #{source}: #{err.lines.last.to_s.strip}"
        return nil
      end
      warn "dilla sample-flip: ffmpeg said #{out}" unless out.empty?
      data = File.binread(raw.path)
      data.unpack("e*")
    ensure
      raw&.close!
    end

    # Chroma via Goertzel: energy at each pitch class over harmonics 1-4.
    def chroma(samples, offset, length)
      step = 8 # decimate for speed
      n = (length / step).to_i
      chroma = Array.new(12, 0.0)
      12.times do |pc|
        chroma[pc] = goertzel_energy(samples, offset, n, step, pc)
      end
      total = chroma.sum
      total.positive? ? chroma.map { |c| c / total } : chroma
    end

    def goertzel_energy(samples, offset, n, step, pc)
      energy = 0.0
      [1, 2, 3, 4].each do |h|
        f = 65.41 * (2.0**(pc / 12.0)) * h
        next if f > 4000

        coef = 2.0 * Math.cos(2.0 * Math::PI * f * step / SAMPLE_RATE)
        s1 = s2 = 0.0
        i = 0
        while i < n
          s = samples[offset + i * step] || 0.0
          s0 = s + coef * s1 - s2
          s2 = s1
          s1 = s0
          i += 1
        end
        power = s1 * s1 + s2 * s2 - coef * s1 * s2
        energy += Math.sqrt(power.clamp(0.0, 1.0 / 0.0))
      end
      energy
    end

    def slices_for(samples, slice_count)
      slice_len = samples.length / slice_count
      slice_count.times.map do |idx|
        start = idx * slice_len
        chroma = chroma(samples, start, slice_len)
        pitch_class = chroma.each_with_index.max_by { |energy, _| energy }&.last || 0
        { index: idx, start:, length: slice_len, chroma:, pitch_class:, vocal: false, shift: 0.0 }
      end
    end

    def score_slice(slice, chord_pcs)
      score = 0.0
      chord_pcs.each do |pc|
        score += slice[:chroma][pc % 12]
      end
      score / chord_pcs.length
    end

    # Picks chops for the phrase plan: best-matching slice per chord slot,
    # never the same slice twice in a row, deterministic given the plan.
    def plan_chops(slice_data, chord_slots)
      chosen = []
      last = nil
      chord_slots.each do |pcs|
        ranked = slice_data.sort_by { |s| -score_slice(s, pcs) }
        pick = ranked.find { |s| s[:index] != last } || ranked.first
        chosen << pick
        last = pick[:index]
      end
      chosen
    end

    def build_motif(rng)
      figure = FIGURES[rng.rand(FIGURES.length)]
      degree = rng.rand(3)
      MOTIF_BARS.times.flat_map do |bar|
        slots = bar.zero? ? figure : answer(figure)
        slots.map do |step|
          here = degree
          leap = rng.rand < 0.25
          move = leap ? [2, 3, -2, -3][rng.rand(4)] : [1, -1][rng.rand(2)]
          move = -move if (degree + move) > DEGREE_CEILING || (degree + move) < DEGREE_FLOOR
          degree = (degree + move).clamp(DEGREE_FLOOR, DEGREE_CEILING)
          { bar:, step:, degree: here, accent: step.zero? ? 1.0 : 0.82 }
        end
      end
    end

    def answer(figure)
      dropped = figure.last
      kept = figure[0...-1]
      pickup = [14, 13, 15, 11, 10].find { |p| !kept.include?(p) && p != dropped }
      result = (kept + [pickup].compact).sort
      result == figure ? kept : result
    end

    def best_slice(slices, target_pc, previous_index, rng)
      scored = slices.filter_map do |slice|
        shift = semitone_distance(slice[:pitch_class], target_pc)
        limit = slice[:vocal] ? MAX_VOCAL_SHIFT : MAX_SHIFT_SEMITONES
        next if shift.abs > limit

        cost = shift.abs.to_f
        cost += 3.0 if slice[:index] == previous_index
        cost += rng.rand * 0.4
        { slice:, shift:, cost: }
      end
      scored.min_by { |s| s[:cost] }
    end

    def semitone_distance(from_pc, to_pc)
      diff = (to_pc - from_pc) % 12
      diff > 6 ? diff - 12 : diff
    end

    def arrange(slices, chord_tones, bars:, seed:)
      return [] if slices.empty? || chord_tones.empty?

      rng = Random.new(seed)
      vocals = slices.select { |s| s[:vocal] }
      instruments = slices.reject { |s| s[:vocal] }
      instruments = slices if instruments.empty?
      motif = build_motif(rng)
      variant = build_motif(rng)
      context = { chord_tones: chord_tones, vocals: vocals, instruments: instruments,
                  rng: rng, flip_rng: Random.new(seed ^ 0x7e7e), vocal_rng: Random.new(seed ^ 0x3131) }
      events = []
      previous = nil

      (0...bars).step(MOTIF_BARS).each_with_index do |bar0, repetition|
        next if repetition.positive? && rng.rand < REST_CHANCE

        phrase = ((repetition % 4) == 3) ? variant : motif
        phrase.each do |note|
          event = arrange_note(note, bar0, bars, context, previous)
          next unless event

          events << event
          previous = event[:slice][:index]
        end
      end
      events
    end

    def arrange_note(note, bar0, bars, context, previous)
      bar = bar0 + note[:bar]
      return nil if bar >= bars

      tones = context[:chord_tones][bar % context[:chord_tones].length]
      return nil if tones.nil? || tones.empty?

      want_vocal = context[:vocals].any? && [0, 8].include?(note[:step]) &&
                   context[:vocal_rng].rand < VOCAL_CHANCE
      pool = want_vocal ? context[:vocals] : context[:instruments]
      target = tones[note[:degree] % tones.length]
      pick = best_slice(pool, target, previous, context[:rng])
      pick ||= best_slice(context[:instruments], target, previous, context[:rng]) if want_vocal
      return nil unless pick

      reverse = note[:step] >= 10 && context[:flip_rng].rand < REVERSE_CHANCE
      { bar: bar, step: note[:step], slice: pick[:slice], reverse: reverse,
        vocal: pick[:slice][:vocal], shift: pick[:shift], gain: note[:accent], degree: note[:degree] }
    end

    def plan_phrases(slices, chord_tones, bars:, seed:)
      arrange(slices, chord_tones, bars:, seed:).map do |event|
        { bar: event[:bar], step: event[:step], slice_index: event[:slice][:index],
          shift: event[:shift], gain: event[:gain], reverse: event[:reverse] }
      end
    end
  end
end

require "tempfile"

module Dilla
  # mix & render

  # Freeverb-shaped plate: eight damped combs and four allpasses per channel.
  # Two combs and one allpass ring at fixed frequencies, which is the grain
  # that makes a small room read as a box rather than a space. Four taps in
  # the first 25 ms sit in front of the tail: they are what tells the ear the
  # size of the room, which a diffuse wash alone cannot.
  #
  # The mixer uses this for its bus sends and the master uses it for the
  # browser's experimental space control, so both hear the same room.
  module Plate
    COMB_TUNING = [1116, 1188, 1277, 1356, 1422, 1491, 1557, 1617].freeze
    ALLPASS_TUNING = [556, 441, 341, 225].freeze
    EARLY_TAPS_MS = [[7.0, 0.42], [11.0, 0.30], [17.0, 0.22], [23.0, 0.16]].freeze
    SPREAD = 23

    module_function

    def networks(size)
      scale = 0.6 + size.to_f.clamp(0.0, 1.0)
      combs = COMB_TUNING.map { |t| { buf: Array.new((t * scale).to_i, 0.0), idx: 0, damp: 0.0 } }
      combs_r = COMB_TUNING.map { |t| { buf: Array.new(((t + SPREAD) * scale).to_i, 0.0), idx: 0, damp: 0.0 } }
      aps = ALLPASS_TUNING.map { |t| { buf: Array.new((t * scale).to_i, 0.0), idx: 0 } }
      aps_r = ALLPASS_TUNING.map { |t| { buf: Array.new(((t + SPREAD) * scale).to_i, 0.0), idx: 0 } }
      [combs, combs_r, aps, aps_r, 0.70 + size.to_f.clamp(0.0, 1.0) * 0.25]
    end

    def sample(network, mono)
      combs, combs_r, aps, aps_r, fb = network
      l = comb_bank_sum(combs, mono, fb) * 0.45
      r = comb_bank_sum(combs_r, mono, fb) * 0.45
      aps.each { |ap| l = allpass_step(ap, l) }
      aps_r.each { |ap| r = allpass_step(ap, r) }
      advance_delay_indices!(combs)
      advance_delay_indices!(combs_r)
      advance_allpass_indices!(aps)
      advance_allpass_indices!(aps_r)
      [l, r]
    end

    def early_taps
      taps = EARLY_TAPS_MS.map { |ms, gain| [(ms / 1000.0 * SAMPLE_RATE).round, gain] }
      depth = taps.map(&:first).max + 1
      { taps:, depth:, left: Array.new(depth, 0.0), right: Array.new(depth, 0.0), pos: 0 }
    end

    def tap_pair(state, l, r)
      depth = state[:depth]
      state[:left][state[:pos]] = l
      state[:right][state[:pos]] = r
      el = 0.0
      er = 0.0
      state[:taps].each do |delay, gain|
        idx = (state[:pos] - delay) % depth
        el += state[:left][idx] * gain
        er += state[:right][idx] * gain
      end
      state[:pos] = (state[:pos] + 1) % depth
      [el, er]
    end

    def comb_bank_sum(bank, mono, fb, damp = 0.25)
      sum = 0.0
      bank.each do |comb|
        out = comb[:buf][comb[:idx]]
        comb[:damp] = (out * (1.0 - damp)) + (comb[:damp] * damp)
        comb[:buf][comb[:idx]] = mono + (comb[:damp] * fb)
        sum += out
      end
      sum / bank.length
    end

    def allpass_step(state, input)
      ap_out = state[:buf][state[:idx]]
      state[:buf][state[:idx]] = input - (ap_out * 0.5)
      ap_out + (state[:buf][state[:idx]] * 0.5)
    end

    def advance_delay_indices!(bank)
      bank.each do |comb|
        comb[:idx] += 1
        comb[:idx] = 0 if comb[:idx] >= comb[:buf].length
      end
    end

    def advance_allpass_indices!(bank)
      bank.each do |ap|
        ap[:idx] += 1
        ap[:idx] = 0 if ap[:idx] >= ap[:buf].length
      end
    end
  end

  class Mixer
    attr_reader :duration_s, :bpm

    def initialize(duration_s, rig, rng, bpm: 86.0)
      @n = (duration_s * SAMPLE_RATE).to_i + 1
      @duration_s = duration_s
      @rig = rig
      @rng = rng
      @bpm = bpm.to_f
      @buses = {
        drums: Stereo.new(@n), sub: Stereo.new(@n), bass: Stereo.new(@n),
        chords: Stereo.new(@n), melody: Stereo.new(@n), foley: Stereo.new(@n),
        sample: Stereo.new(@n), vinyl: Stereo.new(@n)
      }
      # Boom-bap puts the drums in front and lets the bass lock to the kick. A
      # sustained bass louder than the kit is the tell of a synthetic mix: it
      # fills the RMS floor and leaves nothing for the transients to sit on.
      @gain = { drums: 1.55, sub: 0.85, bass: 0.50, chords: 0.45, melody: 0.36,
                foley: 0.30, sample: 0.5, vinyl: 0.0 }
    end

    attr_reader :buses

    def bus(name) = @buses.fetch(name)

    def gain!(name, db)
      @gain[name] = @gain.fetch(name) * (10.0**(db / 20.0)) if db && db != 0
    end

    def set_gain(name, value) = @gain[name] = value

    # Kick envelope on a 1 ms grid drives the sidechain duck. The bed breathes
    # with the kick instead of pumping on a timer.
    def sidechain_curve!(drum_events, amount, release_ms)
      return Array.new((@n / 441), 1.0) if amount.to_f <= 0

      grid_n = @n / 441 + 2
      curve = Array.new(grid_n, 0.0)
      drum_events.each do |ev|
        next unless ev.lane == :kick

        start = (ev.time * 1000).to_i
        len = [(release_ms + 60).to_i, 260].min
        i = 0
        while i < len
          idx = start + i
          break if idx >= grid_n

          v = (1.0 - i.to_f / len)
          curve[idx] = [curve[idx], v * ev.vel].max
          i += 1
        end
      end
      curve.map { |v| 1.0 - amount * v }
    end

    def duck!(bus_name, curve)
      b = bus(bus_name)
      i = 0
      n = b.l.length
      while i < n
        g = curve[i / 441] || 1.0
        b.l[i] *= g
        b.r[i] *= g
        i += 1
      end
    end

    # Vinyl bed: filtered noise plus deterministic crackle spikes. Level from
    # the rig, scaled by --vcs (vinyl-crackle saturation, 0..1). The rig's
    # crackle value scales spike amplitude and density, and the spikes are
    # high-passed at 200 Hz so they sit above the kick rather than inside it.
    def render_vinyl(vcs)
      level = @rig.dig("vinyl", "level").to_f * (0.35 + 0.65 * vcs.to_f.clamp(0.0, 1.0))
      crackle = @rig.dig("vinyl", "crackle").to_f.clamp(0.0, 1.0)
      @gain[:vinyl] = level
      [@buses[:vinyl].l, @buses[:vinyl].r].each { |channel| vinyl_channel!(channel, crackle) }
    end

    # Noise bed plus high-passed crackle spikes, written in place.
    def vinyl_channel!(channel, crackle)
      off = @rng.rand(NOISE.length / 2)
      n = channel.length
      lp = 0.0
      hp = 0.0
      coef = Math.exp(-2.0 * Math::PI * 6200.0 / SAMPLE_RATE)
      hp_coef = Math.exp(-2.0 * Math::PI * 200.0 / SAMPLE_RATE)
      next_spike = 2205 + @rng.rand(30_000)
      i = 0
      while i < n
        lp += (NOISE[(i + off) % NOISE.length] - lp) * (1.0 - coef)
        s = lp * 0.6
        if i >= next_spike
          spike = NOISE[(i * 5 + off) % NOISE.length] * (0.35 + 0.4 * @rng.rand) * (0.5 + crackle)
          hp += (spike - hp) * (1.0 - hp_coef)
          s += spike - hp
          next_spike = i + ((1100 + @rng.rand(34_000)) * (1.15 - 0.6 * crackle)).to_i
        end
        channel[i] = s
        i += 1
      end
      channel
    end

    # Dub delay on a send: tempo-synced, low-passed in the loop, feedback.
    def apply_delay(send_bus, into, time_div, feedback, lowpass, throw_prob, rng)
      b = @buses.fetch(send_bus)
      d = @buses.fetch(into)
      delay_n = [(time_div * 2.0 * 60.0 / @bpm * SAMPLE_RATE).to_i, 1].max
      loop_lp = 0.0
      coef = Math.exp(-2.0 * Math::PI * lowpass / SAMPLE_RATE)
      buf = Array.new(delay_n, 0.0)
      read = 0
      i = 0
      n = d.l.length
      while i < n
        s = (b.l[i] + b.r[i]) * 0.5
        if s.abs > 0.02 && rng.rand < throw_prob
          buf[read] = s
        end
        loop_lp += (buf[read] - loop_lp) * (1.0 - coef)
        buf[read] = loop_lp * feedback
        d.l[i] += loop_lp * 0.5
        d.r[i] += loop_lp * 0.42
        read += 1
        read = 0 if read >= delay_n
        i += 1
      end
    end

    def apply_reverb(send_bus, into, size, level)
      b = @buses.fetch(send_bus)
      d = @buses.fetch(into)
      plate = Plate.networks(size)
      taps = Plate.early_taps
      i = 0
      n = d.l.length
      while i < n
        l, r = Plate.sample(plate, (b.l[i] + b.r[i]) * 0.5)
        el, er = Plate.tap_pair(taps, b.l[i], b.r[i])
        d.l[i] += (l + el) * level
        d.r[i] += (r + er) * level
        i += 1
      end
    end

    # Test seam: the plate lives in Plate so the master can share it.
    def reverb_networks(size)
      Plate.networks(size)
    end

    def mixdown
      mix = Stereo.new(@n)
      @buses.each do |name, b|
        g = @gain.fetch(name)
        next if g.zero?

        i = 0
        ml = mix.l
        mr = mix.r
        bl = b.l
        br = b.r
        while i < @n
          ml[i] += bl[i] * g
          mr[i] += br[i] * g
          i += 1
        end
      end
      mix
    end

    # Post-gain RMS: the share the mix actually carries, not the raw bus.
    def rms(bus_name)
      b = bus(bus_name)
      g = @gain.fetch(bus_name, 1.0)
      sum = 0.0
      i = 0
      n = b.l.length
      step = 4
      count = 0
      while i < n
        v = (b.l[i] + b.r[i]) * 0.5 * g
        sum += v * v
        count += 1
        i += step
      end
      count.positive? ? Math.sqrt(sum / count) : 0.0
    end
  end
end

module Dilla
  # master chain

  module Master
    module_function

    def dc_block!(mix)
      hp_l = hp_r = 0.0
      prev_l = prev_r = 0.0
      coef = Math.exp(-2.0 * Math::PI * 18.0 / SAMPLE_RATE)
      i = 0
      n = mix.l.length
      while i < n
        l = mix.l[i]
        r = mix.r[i]
        hp_l = l - prev_l + coef * hp_l
        hp_r = r - prev_r + coef * hp_r
        prev_l = l
        prev_r = r
        mix.l[i] = hp_l
        mix.r[i] = hp_r
        i += 1
      end
    end

    def degrade!(mix, bits: 12, hz: 9000.0)
      levels = 2**(bits - 1)
      [mix.l, mix.r].each do |ch|
        ch.map! { |v| (v * levels).round / levels.to_f }
        one_pole_lp!(ch, hz)
      end
    end

    def tilt!(mix, db_low)
      gain = 10.0**(db_low / 20.0)
      coef = Math.exp(-2.0 * Math::PI * 180.0 / SAMPLE_RATE)
      [mix.l, mix.r].each do |ch|
        state = 0.0
        i = 0
        n = ch.length
        while i < n
          state += (ch[i] - state) * (1.0 - coef)
          ch[i] += state * (gain - 1.0)
          i += 1
        end
      end
    end

    # The rigs declare a transport wobble (rate_hz, depth_ms) that nothing used.
    # Tape speed drift moves sample position, not level: a seeded mean-reverting
    # walk at the rig's rate, scaled to stay inside a well-set machine's ±0.1 %
    # rather than a chorus pedal's swing.
    def wobble!(mix, cfg, rng)
      rate = cfg.fetch("rate_hz", 0.0).to_f
      depth_ms = cfg.fetch("depth_ms", 0.0).to_f
      return if rate <= 0.0 || depth_ms <= 0.0 || mix.l.empty?

      deviation_samples = depth_ms / 1000.0 * 0.12 * SAMPLE_RATE
      [mix.l, mix.r].each_with_index do |channel, index|
        source = channel.dup
        walk = AnalogCore::StochasticWalk.new(
          # the right channel runs a touch slower, the way a skewed tape path does
          rate_hz: rate * (index.zero? ? 1.0 : 0.93),
          depth: 1.0, rng: Random.new(rng.rand(2**31)), sample_rate: SAMPLE_RATE
        )
        origin = walk.next_value
        n = channel.length
        i = 0
        while i < n
          offset = i.zero? ? 0.0 : (walk.next_value - origin).clamp(-2.5, 2.5) * deviation_samples * 0.5
          pos = (i - offset).clamp(0.0, (n - 1).to_f)
          j = pos.floor
          frac = pos - j
          nxt = j + 1 < n ? source[j + 1] : source[j]
          channel[i] = source[j] * (1.0 - frac) + nxt * frac
          i += 1
        end
      end
    end

    # Knee soft clip: linear below the knee, so quiet passages and transients
    # pass through untouched, then a tanh shoulder that rounds only what would
    # clip. A bare tanh bends the whole waveform, which is why it costs crest
    # factor the way a limiter does; tape stays linear until the level runs out
    # of headroom and only then rounds.
    def saturate!(mix, drive, knee: 0.55, ceiling: 1.0)
      n = mix.l.length
      span = ceiling - knee
      [mix.l, mix.r].each do |ch|
        i = 0
        while i < n
          x = ch[i] * drive
          ax = x.abs
          if ax > knee
            over = [(ax - knee) / span, 1.0].min
            ch[i] = (x.negative? ? -1.0 : 1.0) * (knee + span * Math.tanh(over))
          else
            ch[i] = x
          end
          i += 1
        end
      end
    end

    # Asymmetric saturation as a parallel harmonic injector: the linear part of
    # the curve is subtracted, so only the curvature — the second harmonic the
    # asymmetry creates — is added back. Level and crest survive; the console
    # colour does not come at the price of the transient.
    def warmth!(mix, amount = 0.16, drive = 1.0, depth = 0.22)
      bias = amount.to_f
      return if bias <= 0.0

      anchor = Math.tanh(bias)
      slope = drive * (1.0 - anchor * anchor)
      [mix.l, mix.r].each do |ch|
        i = 0
        n = ch.length
        while i < n
          x = ch[i]
          ch[i] = x + depth * (Math.tanh(drive * x + bias) - anchor - slope * x)
          i += 1
        end
      end
    end

    # Boom-bap sits quieter than a brick-walled master: pull hot renders back
    # toward the genre's loudness instead of normalizing into the red. A quiet
    # render is returned untouched — the reference is a ceiling, not a floor.
    def steer_to_reference!(mix, reference: -9.5)
      lufs = lufs_estimate(mix)
      return lufs if lufs <= reference

      trim = 10.0**((reference - lufs) / 20.0)
      i = 0
      n = mix.l.length
      while i < n
        mix.l[i] *= trim
        mix.r[i] *= trim
        i += 1
      end
      lufs_estimate(mix)
    end

    def normalize!(mix, ceiling = 0.94)
      peak = 0.0
      i = 0
      n = mix.l.length
      while i < n
        p = mix.l[i].abs
        p = mix.r[i].abs if mix.r[i].abs > p
        peak = p if p > peak
        i += 1
      end
      return mix if peak.zero?

      g = ceiling / peak
      i = 0
      while i < n
        mix.l[i] *= g
        mix.r[i] *= g
        i += 1
      end
      mix
    end

    # Feed-forward peak limiter with two blocks of lookahead. The gain follows
    # the loudest sample in the coming window, so the reduction arrives before
    # the transient, and it is smoothed with a fast attack and a slow release so
    # the gain never steps. normalize! alone pins one sample to the ceiling and
    # leaves every other peak at whatever relationship it happened to have.
    def limit!(mix, ceiling: 0.94, lookahead_ms: 5.0, release_ms: 120.0)
      n = mix.l.length
      return mix if n.zero?

      block = [(lookahead_ms / 1000.0 * SAMPLE_RATE).round, 1].max
      bmax = block_peaks(mix, block)
      attack = Math.exp(-1.0 / [block / 4.0, 1.0].max)
      release = Math.exp(-1.0 / [(release_ms / 1000.0 * SAMPLE_RATE), 1.0].max)
      gain = 1.0
      i = 0
      while i < n
        b = i / block
        window = b + 1 < bmax.length && bmax[b + 1] > bmax[b] ? bmax[b + 1] : bmax[b]
        target = window > ceiling ? ceiling / window : 1.0
        gain = target + (gain - target) * (target < gain ? attack : release)
        mix.l[i] = (mix.l[i] * gain).clamp(-ceiling, ceiling)
        mix.r[i] = (mix.r[i] * gain).clamp(-ceiling, ceiling)
        i += 1
      end
      mix
    end

    # Peak per lookahead block. A sample reads its own block and the next one,
    # which is the lookahead the gain envelope follows.
    def block_peaks(mix, block)
      peaks = Array.new((mix.l.length.to_f / block).ceil, 0.0)
      i = 0
      n = mix.l.length
      while i < n
        b = i / block
        p = mix.l[i].abs
        p = mix.r[i].abs if mix.r[i].abs > p
        peaks[b] = p if p > peaks[b]
        i += 1
      end
      peaks
    end

    # Sample peak in dBFS. Linear interpolation cannot exceed the samples it
    # joins, so this is not an inter-sample meter; a band-limited oversampler
    # would be needed for that, and is queued rather than claimed.
    def peak_db(mix)
      peak = 0.0
      n = mix.l.length
      i = 0
      while i < n - 1
        [mix.l, mix.r].each do |ch|
          a = ch[i]
          d = ch[i + 1] - a
          k = 0
          while k < 4
            v = (a + d * (k / 4.0)).abs
            peak = v if v > peak
            k += 1
          end
        end
        i += 1
      end
      20.0 * Math.log10([peak, 1e-9].max)
    end

    # Raised-cosine fades. A linear ramp has a corner at both ends, which clicks
    # on a hard start and leaves a seam on a long decay. The out-fade is skipped
    # when the last stretch is already silent, so a tail that decayed on its own
    # is not cut a second time.
    def fades!(mix, fade_in_s = 0.02, fade_out_s = 1.4)
      n = mix.l.length
      return mix if n < 2

      apply_fade!(mix, 0, [(fade_in_s * SAMPLE_RATE).to_i, 1].max, :in)
      start = [n - (fade_out_s * SAMPLE_RATE).to_i, 0].max
      apply_fade!(mix, start, n - 1 - start, :out) unless start.positive? && silent_tail?(mix, start)
      mix
    end

    def apply_fade!(mix, from, length, direction)
      return if length <= 0

      i = 0
      while i <= length && from + i < mix.l.length
        phase = i.to_f / length
        gain = direction == :in ? 0.5 - 0.5 * Math.cos(Math::PI * phase) : 0.5 + 0.5 * Math.cos(Math::PI * phase)
        idx = from + i
        mix.l[idx] *= gain
        mix.r[idx] *= gain
        i += 1
      end
    end

    def silent_tail?(mix, from)
      threshold = 10.0**(-60.0 / 20.0)
      i = from
      n = mix.l.length
      while i < n
        return false if mix.l[i].abs > threshold || mix.r[i].abs > threshold

        i += 1
      end
      true
    end

    # A restrained high shelf preserves lo-fi character without muffling
    # the whole mix. Apply after wear and before DC removal and headroom.
    def air!(mix, db = 2.2, frequency: 2_500.0)
      return if db.to_f.zero?

      gain = 10.0**(db.to_f / 20.0) - 1.0
      coef = Math.exp(-2.0 * Math::PI * frequency.to_f / SAMPLE_RATE)
      [mix.l, mix.r].each do |channel|
        state = 0.0
        channel.each_index do |i|
          state += (channel[i] - state) * (1.0 - coef)
          channel[i] += (channel[i] - state) * gain
        end
      end
    end

    # Fixed makeup for tone stages that remove more energy than they add.
    # The reference steer below still owns the final loudness ceiling.
    def gain!(mix, db)
      return if db.to_f.zero?

      factor = 10.0**(db.to_f / 20.0)
      [mix.l, mix.r].each do |channel|
        channel.each_index { |i| channel[i] *= factor }
      end
    end

    # Low shelf for restoring sub weight without touching the low mids.
    # The one-pole split keeps the change shallow and phase-simple.
    def low_shelf!(mix, db, hz: 55.0)
      return if db.to_f.zero?

      gain = 10.0**(db.to_f / 20.0) - 1.0
      coef = Math.exp(-2.0 * Math::PI * hz.to_f / SAMPLE_RATE)
      [mix.l, mix.r].each do |channel|
        state = 0.0
        channel.each_index do |i|
          state += (channel[i] - state) * (1.0 - coef)
          channel[i] += state * gain
        end
      end
    end

    # The browser's space control: a parallel plate behind the dry mix.
    # The send is shallow so the drums keep their front edge.
    def space!(mix, amount, size: 0.7)
      amount = amount.to_f.clamp(0.0, 1.0)
      return if amount.zero?

      plate = Plate.networks(size)
      taps = Plate.early_taps
      wet = amount * 0.22
      dry = 1.0 - wet
      i = 0
      n = mix.l.length
      while i < n
        l, r = Plate.sample(plate, (mix.l[i] + mix.r[i]) * 0.5)
        el, er = Plate.tap_pair(taps, mix.l[i], mix.r[i])
        mix.l[i] = (mix.l[i] * dry) + ((l + el) * wet)
        mix.r[i] = (mix.r[i] * dry) + ((r + er) * wet)
        i += 1
      end
    end

    # The browser's morph control: a presence lift around 900-3500 Hz and a
    # matching high-shelf cut, so the top softens as the mids come forward.
    def morph!(mix, amount)
      amount = amount.to_f.clamp(0.0, 1.0)
      return if amount.zero?

      peaking!(mix, 900.0 + (2_600.0 * amount), 3.0 * amount, q: 0.7)
      air!(mix, -5.0 * amount, frequency: 4_200.0)
    end

    # RBJ notch, mixed dry/wet so the hum trim stays shallow. The browser
    # uses the same shape at 50 and 100 Hz with the default LAB amount.
    def notch!(mix, hz, q: 12.0, amount: 1.0)
      amount = amount.to_f.clamp(0.0, 1.0)
      return if amount.zero?

      omega = 2.0 * Math::PI * hz.to_f / SAMPLE_RATE
      alpha = Math.sin(omega) / (2.0 * q.to_f)
      cosine = Math.cos(omega)
      b0 = 1.0
      b1 = -2.0 * cosine
      b2 = 1.0
      a0 = 1.0 + alpha
      a1 = -2.0 * cosine
      a2 = 1.0 - alpha
      dry = 1.0 - amount
      [mix.l, mix.r].each do |channel|
        x1 = x2 = y1 = y2 = 0.0
        channel.each_index do |i|
          x = channel[i]
          y = ((b0 * x) + (b1 * x1) + (b2 * x2) - (a1 * y1) - (a2 * y2)) / a0
          x2 = x1
          x1 = x
          y2 = y1
          y1 = y
          channel[i] = (dry * x) + (amount * y)
        end
      end
    end

    # RBJ peaking band. A narrow dip at 120-250 Hz removes boxiness while
    # leaving the bass fundamental and the chord body on either side.
    def peaking!(mix, hz, db, q: 0.9)
      return if db.to_f.zero?

      amplitude = 10.0**(db.to_f / 40.0)
      omega = 2.0 * Math::PI * hz.to_f / SAMPLE_RATE
      alpha = Math.sin(omega) / (2.0 * q.to_f)
      cosine = Math.cos(omega)
      b0 = 1.0 + (alpha * amplitude)
      b1 = -2.0 * cosine
      b2 = 1.0 - (alpha * amplitude)
      a0 = 1.0 + (alpha / amplitude)
      a1 = -2.0 * cosine
      a2 = 1.0 - (alpha / amplitude)
      [mix.l, mix.r].each do |channel|
        x1 = x2 = y1 = y2 = 0.0
        channel.each_index do |i|
          x = channel[i]
          y = ((b0 * x) + (b1 * x1) + (b2 * x2) - (a1 * y1) - (a2 * y2)) / a0
          x2 = x1
          x1 = x
          y2 = y1
          y1 = y
          channel[i] = y
        end
      end
    end

    # Preserve the mono sum; change only the stereo difference.
    # Mid/side width. `mono_below` folds the side channel's low end to the
    # centre: a wide sub is a phase problem on every club system, and the ear
    # cannot localise it anyway.
    def width!(mix, amount = 1.08, mono_below: 0.0)
      cutoff = mono_below.to_f
      return if amount == 1.0 && cutoff <= 0.0

      coef = cutoff.positive? ? Math.exp(-2.0 * Math::PI * cutoff / SAMPLE_RATE) : 0.0
      side_lp = 0.0
      mix.l.each_index do |i|
        mid = (mix.l[i] + mix.r[i]) * 0.5
        side = (mix.l[i] - mix.r[i]) * 0.5
        if cutoff.positive?
          side_lp += (side - side_lp) * (1.0 - coef)
          side -= side_lp
        end
        side *= amount
        mix.l[i] = mid + side
        mix.r[i] = mid - side
      end
    end

    # K-weighted loudness estimate: high shelf +4 dB at 1.5 kHz, 38 Hz
    # high-pass, then gated mean square. Close enough to steer by.
    def lufs_estimate(mix)
      mono, mean_sq = k_weighted_mono(mix)
      lufs = -0.691 + 10.0 * Math.log10(mean_sq.clamp(1e-12, 1e12))
      gate_loudness(mono, lufs)
    end

    def k_weighted_mono(mix)
      shelf_coef = Math.exp(-2.0 * Math::PI * 1000.0 / SAMPLE_RATE)
      hp_coef = Math.exp(-2.0 * Math::PI * 38.0 / SAMPLE_RATE)
      state = prev = hp_state = hp_prev = 0.0
      sum = 0.0
      count = 0
      i = 0
      n = mix.l.length
      mono = Array.new(n / 2, 0.0)
      while i < n
        m = (mix.l[i] + mix.r[i]) * 0.5
        state += (m - state) * (1.0 - shelf_coef)
        shelf = m + (m - state) * 0.58
        hp = shelf - hp_prev + hp_coef * hp_state
        hp_prev = shelf
        hp_state = hp
        mono[i / 2] = hp
        sum += hp * hp
        count += 1
        i += 2
      end
      [mono, sum / [count, 1].max]
    end

    # Absolute-gate at -70 LUFS, then relative gate at -10 below the mean.
    def gate_loudness(mono, lufs)
      threshold = lufs - 10.0
      sum2 = 0.0
      count2 = 0
      i = 0
      while i < mono.length
        v = mono[i]
        block = -0.691 + 10.0 * Math.log10((v * v).clamp(1e-12, 1e12))
        if block > threshold
          sum2 += v * v
          count2 += 1
        end
        i += 100
      end
      return lufs if count2.zero?

      -0.691 + 10.0 * Math.log10((sum2 / count2).clamp(1e-12, 1e12))
    end
  end

  # sonitex

  module Sonitex
    module_function

    # One pass of wear: filters, drive, bit depth, wow (slow pitch drift via a
    # re-read of one channel), crackle and hiss, dropouts. instances compound.
    def apply!(mix, preset, instances, rng)
      cfg = Dilla.catalogue.fetch("sonitex").fetch(preset) do
        warn "dilla: unknown sonitex preset #{preset.inspect}; skipping wear"
        return
      end
      instances.to_i.clamp(1, 6).times do |index|
        one_pass!(mix, index.zero? ? cfg : vary(cfg, rng), rng)
      end
      wow_flutter!(mix, cfg, rng)
      head_bump!(mix, cfg)
    end

    # Later instances compound a slightly different wear profile. Variation
    # comes from the render's seeded RNG, so identical seeds still reproduce.
    def vary(cfg, rng)
      cfg.merge(
        "drive" => cfg.fetch("drive", 1.0).to_f * (0.90 + rng.rand * 0.20),
        "lowpass" => cfg.fetch("lowpass", 12_000).to_f * (0.95 + rng.rand * 0.10),
        "wow" => cfg.fetch("wow", 0.0).to_f * (0.70 + rng.rand * 0.60),
        "crackle" => cfg.fetch("crackle", 0.0).to_f * (0.85 + rng.rand * 0.30),
        "hiss" => cfg.fetch("hiss", 0.0).to_f * (0.85 + rng.rand * 0.30)
      )
    end

    def one_pass!(mix, cfg, rng)
      one_pole_hp!(mix.l, cfg["highpass"])
      one_pole_hp!(mix.r, cfg["highpass"])
      one_pole_lp!(mix.l, cfg["lowpass"])
      one_pole_lp!(mix.r, cfg["lowpass"])
      drive = cfg["drive"].to_f
      bits = cfg["bits"].to_i
      levels = 2.0**([bits, 16].min - 1)
      n = mix.l.length
      i = 0
      while i < n
        l = mix.l[i] * drive
        r = mix.r[i] * drive
        l = Math.tanh(l)
        r = Math.tanh(r)
        l = (l * levels).round / levels
        r = (r * levels).round / levels
        mix.l[i] = l
        mix.r[i] = r
        i += 1
      end
      crackle!(mix, cfg["crackle"].to_f, rng)
      hiss!(mix, cfg["hiss"].to_f, rng)
      dropouts!(mix, cfg["dropout"].to_f, rng) if cfg["dropout"].to_f.positive?
    end

    # Tape speed instability moves sample position, not channel amplitude.
    # A pair of bounded, seeded filtered-noise walks replaces the repeating
    # 0.55/5.7 Hz sine pair. The first sample is anchored, and interpolation
    # keeps source reads inside the available sample range.
    def wow_flutter!(mix, cfg, rng)
      wow = [cfg["wow"].to_f, 0.0].max * 0.00035
      flutter = [cfg.fetch("flutter", 0.35).to_f, 0.0].max * 0.00008
      return if (wow <= 0.0 && flutter <= 0.0) || mix.l.empty? || mix.r.empty?

      [mix.l, mix.r].each do |channel|
        drift_channel!(channel, wow, flutter, rng)
      end
    end

    def drift_channel!(channel, wow, flutter, rng)
      source = channel.dup
      channel_rng = Random.new(rng.rand(2**31))
      wow_walk = AnalogCore::StochasticWalk.new(
        rate_hz: 0.55, depth: 1.0, rng: Random.new(channel_rng.rand(2**31)),
        sample_rate: SAMPLE_RATE
      ) if wow.positive?
      flutter_walk = AnalogCore::StochasticWalk.new(
        rate_hz: 5.7, depth: 1.0, rng: Random.new(channel_rng.rand(2**31)),
        sample_rate: SAMPLE_RATE
      ) if flutter.positive?
      wow_origin = wow_walk&.next_value
      flutter_origin = flutter_walk&.next_value
      wow_scale = wow * SAMPLE_RATE / (2.0 * Math::PI * 0.55)
      flutter_scale = flutter * SAMPLE_RATE / (2.0 * Math::PI * 5.7)

      channel.each_index do |i|
        offset = 0.0
        offset += (wow_walk.next_value - wow_origin).clamp(-2.0, 2.0) * wow_scale if i.positive? && wow_walk
        offset += (flutter_walk.next_value - flutter_origin).clamp(-2.0, 2.0) * flutter_scale if i.positive? && flutter_walk

        position = (i + offset).clamp(0.0, source.length - 1.0)
        left = position.floor
        fraction = position - left
        right = [left + 1, source.length - 1].min
        channel[i] = source[left] * (1.0 - fraction) + source[right] * fraction
      end
    end

    def head_bump!(mix, cfg)
      db = cfg.fetch("head_bump_db", 0.0).to_f
      return if db.abs < 0.001
      gain = 10.0**(db / 20.0)
      coefficient = Math.exp(-2.0 * Math::PI * cfg.fetch("head_bump_hz", 65.0).to_f / SAMPLE_RATE)
      [mix.l, mix.r].each do |channel|
        state = 0.0
        channel.each_index do |i|
          state += (channel[i] - state) * (1.0 - coefficient)
          channel[i] += state * (gain - 1.0)
        end
      end
    end

    def crackle!(mix, amount, rng)
      return if amount <= 0

      n = mix.l.length
      next_spike = 1000 + rng.rand(40_000)
      i = 0
      while i < n
        if i >= next_spike
          spike = (rng.rand * 2 - 1) * amount * 0.5
          mix.l[i] = (mix.l[i] + spike).clamp(-1.0, 1.0)
          mix.r[i] = (mix.r[i] + spike * 0.7).clamp(-1.0, 1.0)
          next_spike = i + 900 + rng.rand(44_000)
        end
        i += 1
      end
    end

    def hiss!(mix, amount, rng)
      return if amount <= 0

      n = mix.l.length
      i = 0
      # The noise entry point comes from the render's seeded rng: an unseeded
      # walk broke same-seed reproducibility once the noise buffer became a
      # real stream (before, the constant buffer masked any offset).
      off = rng.rand(NOISE.length)
      while i < n
        h = NOISE[(i + off) % NOISE.length] * amount * 0.06
        mix.l[i] += h
        mix.r[i] += h * 0.8
        i += 1
      end
    end

    def dropouts!(mix, amount, rng)
      n = mix.l.length
      next_drop = rng.rand(n / 2)
      i = 0
      while i < n
        if i >= next_drop
          len = 300 + rng.rand(900)
          j = 0
          g0 = 1.0 - amount * 2.0
          while j < len && i + j < n
            g = [g0, 0.0].max + (1.0 - g0) * (j.to_f / len)
            mix.l[i + j] *= g
            mix.r[i + j] *= g
            j += 1
          end
          i += len
          next_drop = i + rng.rand(n / 3)
        end
        i += 1
      end
    end

    def one_pole_lp!(ch, hz)
      coef = Math.exp(-2.0 * Math::PI * hz / SAMPLE_RATE)
      state = 0.0
      i = 0
      n = ch.length
      while i < n
        state += (ch[i] - state) * (1.0 - coef)
        ch[i] = state
        i += 1
      end
    end

    def one_pole_hp!(ch, hz)
      lp = ch.dup
      one_pole_lp!(lp, hz)
      i = 0
      n = ch.length
      while i < n
        ch[i] -= lp[i]
        i += 1
      end
    end
  end

  # Dependency-free Standard MIDI writer: export the exact score events that
  # the local Ruby renderer plays, with no gem or hosted API dependency.
  module MidiWriter
    PPQN = 960
    DRUM_NOTES = { kick: 36, snare: 38, ghost: 38, hats: 42, open_hat: 46,
                   ride: 51, perc: 75, soulclap: 39 }.freeze
    LANES = [[:conductor, 0, "Tempo"], [:drum, 9, "Drums"], [:chord, 0, "Harmony"],
             [:bass, 1, "Bass"], [:melody, 2, "Melody"], [:foley, 3, "Electronic Foley"]].freeze
    module_function

    def write(path, events, bpm:)
      tempo = (60_000_000.0 / bpm.to_f).round
      tracks = LANES.map do |lane, channel, name|
        rows = lane == :conductor ? [] : Array(events[lane]).flat_map { |event| note_rows(lane, channel, event, bpm) }
        track_chunk(name, rows, tempo: lane == :conductor ? tempo : nil)
      end
      Dilla.atomic_write(path, "MThd".b + [6, 1, tracks.length, PPQN].pack("Nnnn") + tracks.join, binary: true)
      path
    end

    def note_rows(lane, channel, event, bpm)
      notes = if lane == :drum
                [[DRUM_NOTES.fetch(event.lane) { Dilla.industrial_voices.dig(event.lane, "midi") || 37 }, 0.06]]
              elsif event.midi.is_a?(Array)
                event.midi.map { |note| [note, event.dur] }
              elsif event.midi
                [[event.midi, event.dur]]
              else
                []
              end
      notes.flat_map do |note, duration|
        start_tick = [(event.time.to_f * bpm.to_f * PPQN / 60.0).round, 0].max
        end_tick = [((event.time.to_f + [duration.to_f, 0.055].max) * bpm.to_f * PPQN / 60.0).round, start_tick + 1].max
        pitch = note.to_i.clamp(0, 127)
        velocity = (event.vel.to_f * 127).round.clamp(1, 127)
        [[start_tick, 1, [0x90 | channel, pitch, velocity].pack("C*")],
         [end_tick, 0, [0x80 | channel, pitch, 0].pack("C*")]]
      end
    end

    def track_chunk(name, rows, tempo: nil)
      name = name.to_s.b
      events = [[0, -2, [0xff, 0x03, name.bytesize].pack("C*") + name]]
      if tempo
        events << [0, -1, [0xff, 0x51, 0x03, (tempo >> 16) & 0xff, (tempo >> 8) & 0xff, tempo & 0xff].pack("C*")]
        events << [0, -1, [0xff, 0x58, 0x04, 4, 2, 24, 8].pack("C*")]
      end
      events.concat(rows)
      events.sort_by! { |tick, priority, _| [tick, priority] }
      body = String.new(encoding: Encoding::BINARY)
      previous = 0
      events.each do |tick, _priority, bytes|
        body << variable_length([tick - previous, 0].max)
        body << bytes
        previous = tick
      end
      body << "\x00\xff\x2f\x00".b
      "MTrk".b + [body.bytesize].pack("N") + body
    end

    def variable_length(value)
      buffer = value.to_i & 0x7f
      while (value >>= 7).positive?
        buffer = (buffer << 8) | ((value & 0x7f) | 0x80)
      end
      bytes = String.new(encoding: Encoding::BINARY)
      loop do
        byte = buffer & 0xff
        bytes << byte
        break if (byte & 0x80).zero?
        buffer >>= 8
      end
      bytes
    end
  end

  # WAV IO

  module Wav
    module_function

    def write_16bit(path, mix, sample_rate: SAMPLE_RATE)
      n = mix.l.length
      data = String.new(capacity: n * 4)
      i = 0
      while i < n
        l = (mix.l[i].clamp(-1.0, 1.0) * 32_767).round
        r = (mix.r[i].clamp(-1.0, 1.0) * 32_767).round
        data << [l, r].pack("s<s<")
        i += 1
      end
      header = build_header(sample_rate, 2, 16, data.bytesize)
      Dilla.atomic_write(path, header + data, binary: true)
      path
    end

    def build_header(sample_rate, channels, bits, data_bytes)
      byte_rate = sample_rate * channels * bits / 8
      block_align = channels * bits / 8
      ["RIFF", 36 + data_bytes, "WAVE", "fmt ", 16, 1, channels, sample_rate, byte_rate, block_align, bits, "data", data_bytes].pack("A4VA4A4VvvVVvvA4V")
    end
  end
end

module Dilla
  module_function

  # orchestration

  DEFAULT_DRUMS_FOR_STYLE = {
    "j_dilla" => "dilla_shadow_full",
    "general" => "boom_bap"
  }.freeze

  def resolve_render_plan(opts, showcase: nil)
    profiles = catalogue.fetch("production_profiles", {})
    style = profiles.fetch(opts.style.to_s, {})
    prog = resolve_plan_progression(opts, style, showcase)
    style = piece_style(style, prog)
    picked = resolve_plan_instruments(opts, style)
    apply_profile_sample_loop(opts, style)
    bpm = resolve_plan_bpm(opts, style, prog)
    arrangement, form, bars = resolve_plan_form_bars(opts, prog, showcase)
    groove_profile, swing = resolve_plan_groove(opts, style, prog)
    performer = resolve_plan_performer(opts)
    {
      progression: prog, audition: opts.extra["audition"] == true, drums: prog["drum_grid"] ? prog["id"] : picked[:drums], kit: picked[:kit], voice: picked[:voice], rig: picked[:rig], sonitex: picked[:sonitex],
      bpm: bpm, bars: bars, profile: groove_profile, swing: swing, performer_id: performer,
      arrangement: arrangement, form: form,
      vcs: clamp_with_notice(opts.vcs || 0.54, 0.0, 1.0, "--vcs"),
      groove_scale: opts.groove ? clamp_with_notice(opts.groove, 0.85, 1.25, "--groove") : 1.0,
      sonitex_instances: clamp_with_notice(opts.sonitex_instances || 1, 1, 6, "--sonitex-instances").to_i
    }
  end

  # A mirrored piece names its own drums, pocket and keys, and plays no sampled record.
  def piece_style(style, prog)
    return style.reject { |key, _| key == "sample_loop" }.merge(prog.slice("kit", "rig"), "groove_profile" => "on_grid", "sonitex" => "subtle", "voice" => prog.fetch("voice")) if prog["source"] == "techno"
    if prog["source"] == "archive"
      lotus = prog.fetch("id").include?("flylo")
      return style.reject { |key, _| key == "sample_loop" }.merge(
        "kit" => lotus ? "kit_break" : "kit_dust", "voice" => prog.dig("voices", "keys"),
        "rig" => lotus ? "dub_stairs" : "dilla_night", "groove_profile" => "los_angeles",
        "sonitex" => lotus ? "boom_bap" : "subtle")
    end
    return style unless prog["source"] == "piece"

    style.reject { |key, _| key == "sample_loop" }
         .merge("drums" => prog["drums"], "groove_profile" => prog["groove"], "voice" => prog.dig("voices", "keys"))
  end

  def resolve_plan_progression(opts, style, showcase)
    progression_ref = opts.progression || style["progression"] ||
                      (showcase && showcase["progression"]) || showcase_data.fetch("progression")
    progression_by_ref(progression_ref)
  end

  def resolve_plan_instruments(opts, style)
    drum_patterns = catalogue.fetch("drum_patterns").keys.reject { |k| k == "comment" }
    drum_candidate = opts.drums || style["drums"] || DEFAULT_DRUMS_FOR_STYLE.fetch("j_dilla")
    drums = drum_patterns.include?(drum_candidate) ? drum_candidate : DEFAULT_DRUMS_FOR_STYLE.fetch("j_dilla")
    kits = catalogue.fetch("kits").keys.reject { |k| k == "comment" }
    kit_candidate = opts.kit || style["kit"] || "kit_dust"
    kit = kits.include?(kit_candidate) ? kit_candidate : "kit_dust"
    known_voices = voices.keys.reject { |k| k == "comment" }
    voice_candidate = opts.voice || style["voice"] || "rhodes_mark1"
    voice = known_voices.include?(voice_candidate) ? voice_candidate : "rhodes_mark1"
    rigs = catalogue.fetch("rigs").keys.reject { |k| k == "comment" }
    rig_candidate = opts.rig || style["rig"] || "dilla_night"
    rig = rigs.include?(rig_candidate) ? rig_candidate : "dilla_night"
    sonitex_presets = catalogue.fetch("sonitex").keys.reject { |k| k == "comment" }
    wear_candidate = opts.sonitex || style["sonitex"] || "subtle"
    sonitex = sonitex_presets.include?(wear_candidate) ? wear_candidate : "subtle"
    reject_unknown_instruments!(opts, drums: drum_patterns, kits: kits, voices: known_voices, rigs: rigs, sonitex: sonitex_presets)
    { drums: drums, kit: kit, voice: voice, rig: rig, sonitex: sonitex }
  end

  # The substitution above is for a profile that names something this build does
  # not carry. An operator's own flag has no such excuse: rendering a different
  # take than the one asked for, silently, is worse than refusing.
  def reject_unknown_instruments!(opts, known)
    { "--drums" => [opts.drums, known[:drums]], "--kit" => [opts.kit, known[:kits]],
      "--voice" => [opts.voice, known[:voices]], "--rig" => [opts.rig, known[:rigs]],
      "--sonitex" => [opts.sonitex, known[:sonitex]] }.each do |flag, (value, valid)|
      next if value.nil? || valid.include?(value)

      raise UsageError, "#{flag} #{value.inspect} is not one of: #{valid.sort.join(', ')}"
    end
  end

  def clamp_with_notice(value, low, high, flag)
    numeric = value.to_f
    clamped = numeric.clamp(low, high)
    warn "dilla: #{flag} #{value} is outside #{low}-#{high}; using #{clamped}" unless clamped == numeric
    clamped
  end

  # A production profile may ship its own rights-cleared sample record so the
  # chopped-record layer renders reproducibly for everyone; an explicit
  # --sample-loop or SAMPLE_LOOP env always wins, and replay keeps its
  # empty-string suppression.
  def apply_profile_sample_loop(opts, style)
    if !opts.sample_loop && ENV["SAMPLE_LOOP"].to_s.strip.empty? && style["sample_loop"]
      opts.sample_loop = File.expand_path(style["sample_loop"].to_s, ENGINE_ROOT)
    end
  end

  # An explicit recording's own tempo outranks the generic style preset.
  def resolve_plan_bpm(opts, style, prog)
    (opts.bpm || prog["bpm"] || style["bpm"]).to_f.clamp(50.0, 200.0)
  end

  def resolve_plan_form_bars(opts, prog, showcase)
    arrangement = showcase && Array(showcase["arrangement"]).any? ? showcase["arrangement"] : nil
    form = opts.form.to_s
    form = nil if form.empty? || form == "unchanged"
    if form && !catalogue.fetch("composition_forms").key?(form)
      raise ArgumentError, "unknown composition form #{form.inspect}"
    end
    arrangement_bars = Array(arrangement).sum { |section| section.fetch("bars", 0).to_i }
    default_form_bars = form == "arc" ? 16 : nil
    bars = (opts.bars || (arrangement_bars.positive? ? arrangement_bars : nil) ||
            default_form_bars || prog["bars"] || catalogue.dig("defaults", "bars")).to_i.clamp(1, 128)
    [arrangement, form, bars]
  end

  def resolve_plan_groove(opts, style, prog)
    feel = prog["feel"] || {}
    groove_profiles = catalogue.fetch("groove_profiles")
    groove_candidate = opts.profile || style["groove_profile"] || "dilla_shadow"
    groove_profile = groove_profiles.key?(groove_candidate) ? groove_candidate : "dilla_shadow"
    # The measured canon sits just off straight (median 49.6% of the eighth);
    # the feel comes from hit scatter, not from pushing the off-16th late.
    swing = feel.fetch("swing", 51.0).to_f
    [groove_profile, swing]
  end

  def resolve_plan_performer(opts)
    performers = catalogue.fetch("performers")
    opts.performer && performers.any? { |p| p["id"] == opts.performer } ? opts.performer : nil
  end

  def render_audition(opts)
    raise UsageError, "audition requires --out PATH" unless opts.out
    raise UsageError, "audition exports WAV only" if opts.mp3 || opts.video || opts.out.end_with?(".mp3")

    opts.mode = :render
    profile = catalogue.fetch("production_profiles")[opts.source]
    opts.style = opts.source if profile
    opts.progression = profile ? profile.fetch("progression") : opts.source
    opts.bars = 4
    opts.seed ||= 20_261_217
    opts.extra["audition"] = true
    opts.foley = false
    opts.sample_loop = ""
    render(opts)
  end

  def render(opts, showcase: nil, quiet: false)
    out_base = opts.out ? File.expand_path(opts.out) : File.join(ENGINE_ROOT, "demo")
    out_base = out_base.sub(/\.(wav|mp3)\z/, "")
    refuse_existing_outputs!(declare_outputs(opts, out_base), overwrite: opts.overwrite)
    t0 = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    rng = Rng.new(opts.seed)
    plan, performer, groove, kit, voice, rig, drums_cfg = resolve_cast(opts, showcase:, rng:)
    bar_count = plan[:bars]
    tail_s = 2.6
    duration = bar_count * groove.bar_s + tail_s
    mixer = Mixer.new(duration, rig, rng, bpm: plan[:bpm])
    instruments = Instruments.new(kit, voice, theory)
    drum_kit = DrumKit.new(kit, rng: Random.new(rng.seed ^ 0xD11A))
    events = sequence_events(opts, plan, groove, drums_cfg, rig, performer, rng)
    render_drum_events!(mixer, events, drum_kit, kit)
    render_note_events!(mixer, events, plan, instruments, kit)
    render_foley_events!(mixer, events, kit)
    sample_report = apply_sample_flip!(mixer, opts, groove, plan, rng:)
    apply_glue!(mixer, events, rig, plan, opts, rng)
    mix, lufs = master_mixdown(mixer, rig, plan, rng)
    stem_shares = bus_shares(mixer)
    outputs = write_render_outputs(
      out_base:, opts:, mix:, events:, plan:, performer:, sample_report:, stem_shares:, duration:, lufs:, rng:
    )
    announce_render(outputs, plan, performer, bar_count, rng,
                    Process.clock_gettime(Process::CLOCK_MONOTONIC) - t0, lufs, quiet:)
  end

  # The take's cast: plan, performer and the catalogue voices it plays.
  def resolve_cast(opts, showcase:, rng:)
    plan = resolve_render_plan(opts, showcase:)
    performers = catalogue.fetch("performers")
    performer = performers.find { |p| p["id"] == plan[:performer_id] } || rng.pick(performers)
    profile = catalogue.fetch("groove_profiles").fetch(plan[:profile]).dup
    profile["spread_ms"] = (profile["spread_ms"].to_f * plan[:groove_scale]).round(2)
    swing = plan[:progression]["source"] == "techno" ? 50.0 : plan[:swing] + performer.fetch("swing_bias", 0.0)
    groove = Groove.new(bpm: plan[:bpm], swing:, profile:, performer:)
    kit = catalogue.fetch("kits").fetch(plan[:kit])
    voice = voices.fetch(plan[:voice])
    rigs = catalogue.fetch("rigs")
    rig = rigs.fetch(plan[:rig])
    rig = rigs.fetch(rig.fetch("extends")).merge(rig) if rig.key?("extends")
    drums_cfg = plan[:progression]["drum_grid"] || catalogue.fetch("drum_patterns").fetch(plan[:drums])
    [plan, performer, groove, kit, voice, rig, drums_cfg]
  end

  def declare_outputs(opts, out_base)
    output_paths = ["#{out_base}.wav", "#{out_base}.quality.json", "#{out_base}.session.json", "#{out_base}.provenance.json"]
    output_paths << (opts.midi_out.to_s.empty? ? "#{out_base}.mid" : File.expand_path(opts.midi_out)) if opts.midi || !opts.midi_out.to_s.empty?
    output_paths << "#{out_base}.mp3" if opts.mp3 || opts.out.to_s.end_with?(".mp3") || opts.out.nil?
    output_paths << "#{out_base}.mp4" if opts.video
    output_paths
  end

  def sequence_events(opts, plan, groove, drums_cfg, rig, performer, rng)
    seq = Sequencer.new(
      progress: plan[:progression], groove:, drums: drums_cfg, rig:, rng:, performer:,
      opts: { bars: plan[:bars], arrangement: plan[:arrangement], foley: opts.foley, form: plan[:form] }
    )
    events = seq.events
    if plan[:form]
      events = CompositionForm.new(plan[:form], bars: plan[:bars]).apply(events, bar_seconds: groove.bar_s, seed: rng.seed)
    end
    events
  end

  # drums & sub
  def render_drum_events!(mixer, events, drum_kit, kit)
    blasts = nil
    events.fetch(:drum).each do |ev|
      samples = drum_lane_samples(ev, drum_kit)
      next unless samples

      pan = pan_for_lane(ev.lane, kit)
      offset = (ev.time * SAMPLE_RATE).round
      mixer.bus(:drums).add_mono!(offset, samples, 1.0 - [pan, 0.0].max, 1.0 + [pan, 0.0].min)
      if ev.lane == :noise_blast
        blasts ||= Stereo.new(mixer.bus(:drums).l.length)
        blasts.add_mono!(offset, samples, 0.7, 0.7)
      end
    end
    plate_into!(blasts, mixer.bus(:drums), 0.65) if blasts
    render_sub_events!(mixer, events, drum_kit)
  end

  def drum_lane_samples(ev, drum_kit)
    case ev.lane
    when :kick then drum_kit.kick(ev.vel)
    when :snare, :ghost then drum_kit.snare(ev.vel)
    when :hats then drum_kit.hat(ev.vel)
    when :open_hat then drum_kit.hat(ev.vel, open: true)
    when :ride then drum_kit.ride(ev.vel)
    when :perc then drum_kit.perc(ev.vel)
    when :soulclap then drum_kit.soulclap(ev.vel)
    when *industrial_voices.keys then industrial_voice(ev)
    end
  end

  def render_sub_events!(mixer, events, drum_kit)
    events.fetch(:drum).each do |ev|
      next unless ev.lane == :kick

      samples = drum_kit.sub(ev.vel)
      mixer.bus(:sub).add_mono!((ev.time * SAMPLE_RATE).round, samples, 0.9, 0.9)
    end
  end

  # chords, bass and melody; a chord-aware accent voice can morph per event
  def render_note_events!(mixer, events, plan, instruments, kit)
    events.fetch(:chord).each do |ev|
      voicing = ev.midi; start = (ev.time * SAMPLE_RATE).round
      event_voice = (ev.meta.is_a?(Hash) && ev.meta["voice"]) || plan[:voice]
      pan_base = voices.fetch(event_voice).fetch("pan", 0.0).to_f
      voicing.each_with_index do |midi, idx|
        spread = voicing.length <= 1 ? 0.0 : (idx.to_f / (voicing.length - 1)) * 0.44 - 0.22
        pan = (spread + pan_base).clamp(-0.7, 0.7)
        mixer.bus(:chords).add_mono!(start, render_note_samples(ev, midi, :chord, plan, instruments, kit), 1.0 - [pan, 0.0].max, 1.0 + [pan, 0.0].min)
      end
    end
    events.fetch(:bass).each do |ev|
      start = (ev.time * SAMPLE_RATE).round
      samples = ev.meta.is_a?(Hash) && ev.meta["voice"] ? render_note_samples(ev, ev.midi, :bass, plan, instruments, kit) : instruments.bass(ev.midi, ev.vel, ev.dur)
      mixer.bus(:bass).add_mono!(start, samples, 0.95, 0.95)
    end
    events.fetch(:melody).each do |ev|
      start = (ev.time * SAMPLE_RATE).round
      samples = render_note_samples(ev, ev.midi, :melody, plan, instruments, kit)
      pan = 0.18 + ((ev.midi % 5) - 2) * 0.06
      mixer.bus(:melody).add_mono!(start, samples, 1.0 - [pan, 0.0].max, 1.0 + [pan, 0.0].min)
    end
  end

  def render_note_samples(ev, midi, lane, plan, instruments, kit)
    meta = ev.meta.is_a?(Hash) ? ev.meta : {}
    voice_name = meta["voice"] || plan[:voice]
    config = voices.fetch(voice_name)
    config = config.merge("brightness" => (config.fetch("brightness", 0.5).to_f + (lane == :melody ? 0.22 : 0.0)).clamp(0.0, 0.95))
    config = config.merge("glide_from" => meta["glide_from"]) if meta["glide_from"]
    engine = (voice_name == plan[:voice] && lane != :melody) ? instruments : Instruments.new(kit, config, theory)
    target_name = meta["morph_to"]
    samples = if target_name && meta.fetch("morph_mix", 0.0).to_f.positive?
                engine.morph_note(midi, ev.vel, ev.dur, voices.fetch(target_name), meta["morph_mix"])
              else
                engine.chord_note(midi, ev.vel, ev.dur)
              end
    score = plan[:progression]
    if lane == :chord && (score["source"] == "archive" || score["id"] == "pressure-print")
      pad = voice_name == (score.dig("voices", "pads") || score["pad"])
      soften_phrase!(samples, pad:, duration: ev.dur)
    end
    samples
  end

  # The browser uses emphasis, compression and inverse EQ. Here a single
  # band split rides the bright portion only; the body is left at unity.
  def soften_phrase!(samples, pad:, duration:)
    pole = 1.0 - Math.exp(-2.0 * Math::PI * (pad ? 2500.0 : 3100.0) / SAMPLE_RATE)
    low = envelope = 0.0
    tail_start = [((duration - (pad ? 0.12 : 0.04)) * SAMPLE_RATE).round, 0].max
    fade = [samples.size - tail_start - 1, 1].max
    samples.map!.with_index do |sample, i|
      low += (sample - low) * pole
      high = sample - low
      magnitude = high.abs
      envelope += (magnitude - envelope) * (magnitude > envelope ? 0.015 : 0.00055)
      attenuation = 1.0 / (1.0 + 8.0 * [envelope - 0.025, 0.0].max)
      gain = i > tail_start ? [1.0 - (i - tail_start).to_f / fade, 0.0].max : 1.0
      (low + high * attenuation) * gain
    end
  end

  def render_foley_events!(mixer, events, kit)
    foley_engine = Instruments.new(kit, voices.fetch("fm_glass"), theory)
    events.fetch(:foley, []).each do |ev|
      start = (ev.time * SAMPLE_RATE).round
      samples = foley_engine.chord_note(ev.midi, ev.vel, ev.dur)
      pan = 0.22 + ((ev.midi % 7) - 3) * 0.045
      mixer.bus(:foley).add_mono!(start, samples, 0.46 - [pan, 0.0].max * 0.12, 0.46 + [pan, 0.0].min * 0.12)
    end
  end

  # balances, ducking, vinyl, delays, reverbs and the snare tail
  def apply_glue!(mixer, events, rig, plan, opts, rng)
    mixer.gain!(:drums, opts.drum_balance.to_f) if opts.drum_balance
    mixer.gain!(:chords, opts.chord_balance.to_f) if opts.chord_balance
    curve = mixer.sidechain_curve!(events.fetch(:drum), rig.dig("sidechain", "amount"), rig.dig("sidechain", "release_ms") || 120)
    %i[chords bass melody foley sample].each { |b| mixer.duck!(b, curve) }

    mixer.render_vinyl(plan[:vcs])
    delay = rig.fetch("delay")
    mixer.apply_delay(:melody, :melody, delay["time_div"], delay["feedback"], delay["lowpass"], delay["throw_melody"].to_f + 0.02, rng)
    mixer.apply_delay(:chords, :chords, delay["time_div"] * 2.0, delay["feedback"] * 0.5, delay["lowpass"] * 0.8, delay["throw_chords"].to_f, rng)
    mixer.apply_delay(:foley, :foley, delay["time_div"] * 0.5, delay["feedback"] * 0.42, delay["lowpass"] * 1.25, 0.24, rng) if events.fetch(:foley, []).any?
    reverb = rig.fetch("reverb")
    mixer.apply_reverb(:melody, :melody, reverb["size"], reverb["level_melody"])
    mixer.apply_reverb(:chords, :chords, reverb["size"], reverb["level_chords"])
    mixer.apply_reverb(:foley, :foley, [reverb["size"].to_f + 0.12, 1.0].min, reverb["level_melody"].to_f * 1.25) if events.fetch(:foley, []).any?
    apply_snare_verb!(mixer, events, reverb)
  end

  # Measured against dilla.html: the shared pieces need its wider image,
  # deeper sub, cleaner 120-250 Hz region and brighter top.
  def piece_master_tone
    {
      "width" => 2.2, "reference_lufs" => -12.0,
      "air_db" => 5.0, "air_hz" => 2_200.0,
      "sub_db" => 4.0, "sub_hz" => 55.0,
      "mud_db" => -6.0, "mud_hz" => 180.0, "mud_q" => 0.9,
      "space" => 0.6, "morph" => 0.55, "hum" => 0.12,
      "makeup_db" => 6.0
    }
  end

  # The master chain: mixdown, tone, saturation and reference loudness.
  def master_mixdown(mixer, rig, plan, rng)
    mix = mixer.mixdown
    tone = rig.fetch("master", {})
    tone = piece_master_tone.merge(tone) if plan[:progression]["source"] == "piece"
    Master.dc_block!(mix)
    Master.tilt!(mix, tone.fetch("tilt_db", 0.8))
    Master.wobble!(mix, rig.fetch("wobble", {}), rng)
    Master.warmth!(mix, 0.16)
    Master.saturate!(mix, 1.04, knee: 0.70)
    Sonitex.apply!(mix, plan[:sonitex], plan[:sonitex_instances], rng)
    Master.degrade!(mix) if catalogue.dig("groove_profiles", plan[:profile], "degrade")
    Master.width!(mix, tone.fetch("width", 1.08), mono_below: 110.0)
    Master.air!(mix, tone.fetch("air_db", 0.8), frequency: tone.fetch("air_hz", 2_500.0))
    Master.low_shelf!(mix, tone.fetch("sub_db", 0.0), hz: tone.fetch("sub_hz", 55.0))
    Master.peaking!(mix, tone.fetch("mud_hz", 180.0), tone.fetch("mud_db", 0.0), q: tone.fetch("mud_q", 0.9))
    Master.space!(mix, tone.fetch("space", 0.0))
    Master.morph!(mix, tone.fetch("morph", 0.0))
    Master.notch!(mix, 50.0, q: 12.0, amount: tone.fetch("hum", 0.0))
    Master.notch!(mix, 100.0, q: 16.0, amount: tone.fetch("hum", 0.0))
    # Saturate and Sonitex are nonlinear stages: on asymmetric material they
    # bend the waveform back toward DC, so block again after the last
    # nonlinear stage and before normalize pins the headroom.
    Master.dc_block!(mix)
    Master.normalize!(mix)
    Master.fades!(mix)
    # The tone stages trade peak headroom for a wider, cleaner image. Make
    # that headroom back after normalize so the limiter, not a quiet file,
    # absorbs the anti-phase peaks.
    Master.gain!(mix, tone.fetch("makeup_db", 0.0))
    lufs = Master.steer_to_reference!(mix, reference: plan[:audition] ? -17.0 : tone.fetch("reference_lufs", -14.0))
    Master.limit!(mix, ceiling: plan[:audition] ? 10.0**(-2.0 / 20.0) : 0.94)
    [mix, lufs]
  end

  def bus_shares(mixer)
    {
      "drums" => mixer.rms(:drums), "sub" => mixer.rms(:sub), "bass" => mixer.rms(:bass),
      "chords" => mixer.rms(:chords), "melody" => mixer.rms(:melody),
      "foley" => mixer.rms(:foley), "sample" => mixer.rms(:sample)
    }
  end

  # write outputs + sidecars, in provenance order
  def write_render_outputs(out_base:, opts:, mix:, events:, plan:, performer:, sample_report:, stem_shares:, duration:, lufs:, rng:)
    dir = File.dirname(out_base)
    FileUtils.mkdir_p(dir)
    wav_path = "#{out_base}.wav"
    Wav.write_16bit(wav_path, mix)
    midi_path = nil
    if opts.midi || !opts.midi_out.to_s.empty?
      midi_path = opts.midi_out.to_s.empty? ? "#{out_base}.mid" : File.expand_path(opts.midi_out)
      FileUtils.mkdir_p(File.dirname(midi_path))
      MidiWriter.write(midi_path, events, bpm: plan[:bpm])
    end
    quality = write_quality(out_base, mix, lufs, stem_shares, duration, plan)
    session = write_session(out_base, plan, performer, events, sample_report, seed: rng.seed)
    mp3_path = nil
    if opts.mp3 || opts.out.to_s.end_with?(".mp3") || opts.out.nil?
      mp3_path = "#{out_base}.mp3"
      ok, _err = encode_mp3(wav_path, mp3_path, overwrite: opts.overwrite)
      mp3_path = nil unless ok
    end
    render_video(opts, wav_path, overwrite: opts.overwrite) if opts.video
    provenance = write_provenance(
      out_base, opts, plan, performer, wav_path, session, quality,
      seed: rng.seed, midi_path:, mp3_path:
    )
    [wav_path, midi_path, mp3_path, provenance]
  end

  def announce_render(outputs, plan, performer, bar_count, rng, seconds, lufs, quiet:)
    wav_path, midi_path, mp3_path, provenance = outputs
    log = format("dilla %s: %s - %s / %s, %.1f BPM, %d bars, seed %s, performer %s, %.1fs render, LUFS %.1f",
                 VERSION, plan[:progression]["title"], plan[:drums], plan[:profile], plan[:bpm], bar_count,
                 rng.seed, performer["id"], seconds, lufs)
    puts log unless quiet
    { seed: rng.seed, performer: performer["id"], bpm: plan[:bpm], path: mp3_path || wav_path,
      wav: wav_path, mp3: mp3_path, midi: midi_path, provenance: provenance, log: log }
  end

  def pan_for_lane(lane, kit)
    key = { kick: "kick", snare: "snare", ghost: "snare", hats: "hat", open_hat: "openhat", ride: "ride", perc: "perc" }[lane]
    return industrial_voices.fetch(lane).fetch("sound").last if industrial_voices.key?(lane)

    kit.dig(key, "pan").to_f
  end

  def apply_snare_verb!(mixer, events, reverb)
    level = reverb["level_drums"].to_f
    return if level <= 0

    # Snare tail: a short bright send so the backbeat sits in a room.
    snare_times = events.fetch(:drum).select { |ev| ev.lane == :snare }
    n = mixer.bus(:drums).l.length
    send = Stereo.new(n)
    snare_times.first(96).each do |ev|
      start = (ev.time * SAMPLE_RATE).round
      len = (0.12 * SAMPLE_RATE).to_i
      i = 0
      while i < len
        idx = start + i
        if idx < n
          v = NOISE[(i * 3 + 7001) % NOISE.length] * (1.0 - i.to_f / len) * ev.vel
          send.l[idx] += v
          send.r[idx] += v
        end
        i += 1
      end
    end
    # Reuse the plate on the send directly into the drums bus.
    plate_into!(send, mixer.bus(:drums), level)
  end

  def plate_into!(send, into, level)
    sizes = [1116, 1397].map { |s| (s * 1.1).to_i }
    ap_size = 331
    combs_l = sizes.map { |s| { buf: Array.new(s, 0.0), idx: 0 } }
    combs_r = sizes.map { |s| { buf: Array.new((s * 1.013).to_i, 0.0), idx: 0 } }
    ap_l = { buf: Array.new(ap_size, 0.0), idx: 0 }
    ap_r = { buf: Array.new(ap_size + 23, 0.0), idx: 0 }
    fb = 0.72
    n = into.l.length
    i = 0
    while i < n
      s = (send.l[i] + send.r[i]) * 0.5
      l = plate_comb_sum(combs_l, s, fb) * 0.2
      r = plate_comb_sum(combs_r, s, fb) * 0.2
      l = plate_allpass_step(ap_l, l)
      r = plate_allpass_step(ap_r, r)
      into.l[i] += l * level
      into.r[i] += r * level
      plate_advance!(combs_l)
      plate_advance!(combs_r)
      ap_l[:idx] += 1; ap_l[:idx] = 0 if ap_l[:idx] >= ap_l[:buf].length
      ap_r[:idx] += 1; ap_r[:idx] = 0 if ap_r[:idx] >= ap_r[:buf].length
      i += 1
    end
  end

  def plate_comb_sum(bank, s, fb)
    sum = 0.0
    bank.each do |c|
      out = c[:buf][c[:idx]]
      c[:buf][c[:idx]] = s + out * fb
      sum += out
    end
    sum
  end

  def plate_allpass_step(state, input)
    out = state[:buf][state[:idx]]
    state[:buf][state[:idx]] = input - out * 0.5
    out + state[:buf][state[:idx]] * 0.5
  end

  def plate_advance!(bank)
    bank.each do |c|
      c[:idx] += 1
      c[:idx] = 0 if c[:idx] >= c[:buf].length
    end
  end

  def refuse_existing_outputs!(paths, overwrite: false)
    Array(paths).compact.each do |path|
      expanded = File.expand_path(path)
      existing = begin
        File.lstat(expanded)
      rescue Errno::ENOENT
        next
      end
      unless existing.file? && !existing.symlink?
        raise ArgumentError, "refusing non-regular output path: #{expanded}"
      end
      next if overwrite

      raise Errno::EEXIST, "output already exists: #{expanded} (use --overwrite to replace it)"
    end
    true
  end

  def encode_mp3(wav_path, mp3_path, overwrite: false)
    return [false, nil] if which("ffmpeg").nil?

    _out, err, status = Studio::Subprocess.capture3("ffmpeg", "-hide_banner", "-loglevel", "error", *(overwrite ? ["-y"] : ["-n"]),
                                                    "-i", wav_path, "-codec:a", "libmp3lame", "-b:a", "192k", mp3_path,
                                                    timeout: 600)
    [status.success?, err]
  end

  def which(binary)
    ENV["PATH"].split(File::PATH_SEPARATOR).each do |dir|
      candidate = File.join(dir, binary)
      return candidate if File.file?(candidate) && File.executable?(candidate)
    end
    nil
  end

  def render_video(opts, wav_path, overwrite: false)
    return unless which("ffmpeg")

    mp4 = "#{wav_path.sub(/\.wav\z/, '')}.mp4"
    _out, err, status = Studio::Subprocess.capture3("ffmpeg", "-hide_banner", "-loglevel", "error", *(overwrite ? ["-y"] : ["-n"]),
                                                    "-i", wav_path, "-filter_complex",
                                                    "[0:a]showwaves=s=1280x360:mode=cline:colors=cyan|magenta[v];" \
                                                    "[0:a]showcqt=s=1280x360:fps=20[cq];[v][cq]vstack[out]",
                                                    "-map", "[out]", "-map", "0:a", "-c:v", "libx264", "-preset", "veryfast",
                                                    "-pix_fmt", "yuv420p", "-c:a", "aac", "-b:a", "192k", "-shortest", mp4,
                                                    timeout: 1800)
    raise "dilla: ffmpeg video failed: #{err.lines.last.to_s.strip}" unless status.success?
    puts "dilla: video -> #{mp4}" if File.file?(mp4)
  end
end

module Dilla
  module_function

  def apply_sample_flip!(mixer, opts, groove, plan, rng:)
    source = opts.sample_loop || ENV["SAMPLE_LOOP"]
    return nil if source.to_s.strip.empty?
    unless File.file?(File.expand_path(source))
      warn "dilla sample-flip: source not found: #{source}"
      return nil
    end

    vol, weight, slices = sample_flip_levels(opts)
    samples = SampleFlip.decode(File.expand_path(source))
    return nil if samples.nil? || samples.length < SAMPLE_RATE

    slice_data = SampleFlip.slices_for(samples, slices)
    crusher = DrumKit.new(catalogue.fetch("kits").fetch(plan[:kit]), rng: Random.new(rng.seed ^ 0x51A7))
    result =
      if opts.sample_motif && slices >= 4
        sample_flip_motif!(mixer, samples, slice_data, groove, plan, crusher, vol, weight, rng)
      else
        sample_flip_chops!(mixer, samples, slice_data, groove, plan, crusher, vol, weight)
      end
    mixer.set_gain(:sample, weight)
    { source: File.expand_path(source), slices: slices, vol: vol, weight: weight }.merge(result)
  end

  def sample_flip_levels(opts)
    vol = (opts.sample_vol || ENV["SAMPLE_LOOP_VOL"] || SampleFlip::DEFAULT_VOL).to_f.clamp(0.0, 1.5)
    weight = (opts.sample_weight || ENV["SAMPLE_LOOP_WEIGHT"] || SampleFlip::DEFAULT_WEIGHT).to_f.clamp(0.0, 1.0)
    slices = (opts.sample_slices || SampleFlip::DEFAULT_SLICES).to_i.clamp(2, 16)
    [vol, weight, slices]
  end

  def sample_flip_motif!(mixer, samples, slice_data, groove, plan, crusher, vol, weight, rng)
    chord_slots = sample_chord_slots(plan)
    events = SampleFlip.plan_phrases(slice_data, chord_slots, bars: plan[:bars], seed: rng.seed)
    if events.empty?
      chop_plan = SampleFlip.plan_chops(slice_data, chord_slots)
      mix_sample_chops!(mixer, samples, slice_data, chop_plan, groove, plan, crusher, vol, weight)
      { picked: chop_plan.map { |c| c[:index] }, motif: false }
    else
      mix_sample_phrases!(mixer, samples, slice_data, events, groove, plan, crusher, vol, weight)
      { picked: events.map { |e| e[:slice_index] }, motif: true, events: events.length }
    end
  end

  def sample_flip_chops!(mixer, samples, slice_data, groove, plan, crusher, vol, weight)
    chop_plan = SampleFlip.plan_chops(slice_data, sample_chord_slots(plan))
    mix_sample_chops!(mixer, samples, slice_data, chop_plan, groove, plan, crusher, vol, weight)
    { picked: chop_plan.map { |c| c[:index] }, motif: false }
  end

  def sample_chord_slots(plan)
    plan[:progression]["chords"].map do |sym|
      parsed = ChordParser.parse(sym, theory)
      pcs = [parsed[:root]] + parsed[:intervals].map { |iv| (parsed[:root] + iv) % 12 }
      pcs.uniq
    end
  end

  def mix_sample_phrases!(mixer, samples, slice_data, events, groove, plan, crusher, vol, weight)
    step_s = groove.sixteenth_s
    events.each do |event|
      chop = slice_data[event[:slice_index]]
      next unless chop

      start_sample = ((event[:bar] * 4.0 * groove.bar_s) + (event[:step] * step_s) * SAMPLE_RATE).round
      length = [(chop[:length] * 0.75 * SAMPLE_RATE).to_i, samples.length - chop[:start]].min
      next if length < 1024

      seg = samples[chop[:start], length].dup
      crusher.one_pole_lp!(seg, 6200.0)
      crusher.crush!(seg, 12)
      gain = vol * (0.7 + weight * 0.5) * (event[:gain] || 1.0)
      mixer.bus(:sample).add_mono!(start_sample, seg, gain * 0.95, gain)
    end
  end

  def mix_sample_chops!(mixer, samples, slice_data, chop_plan, groove, plan, crusher, vol, weight)
    chop_len = (slice_data.first[:length] * 0.5).to_i
    plan[:progression]["chords"].each_with_index do |_sym, idx|
      chop = chop_plan[idx % chop_plan.length]
      start_sample = (idx * (4.0 / plan[:progression]["chords"].length) * groove.bar_s * SAMPLE_RATE).round
      seg = samples[chop[:start], chop_len].dup
      next if seg.nil? || seg.length < 1024

      crusher.one_pole_lp!(seg, 6200.0)
      crusher.crush!(seg, 12)
      gain = vol * (0.7 + weight * 0.5)
      mixer.bus(:sample).add_mono!(start_sample, seg, gain * 0.95, gain)
    end
  end

  # sidecars

  # Inspect a delivery without pretending software can listen to it. Structural
  # checks are machine-verifiable; the overall state remains INCONCLUSIVE until
  # a person has auditioned the render against the checklist.
  # Compare adjacent, hash-bound receipts rather than arbitrary paths from
  # their contents. This is a read-only technical comparison, not an audition.
  def read_take_evidence(path)
    wav = File.expand_path(path.to_s)
    raise ArgumentError, "expected a WAV take" unless wav.end_with?(".wav")
    raise ArgumentError, "WAV missing or unsafe" unless File.file?(wav) && !File.symlink?(wav)
    raise ArgumentError, "WAV exceeds comparison bound" if File.size(wav) > 512 * 1024 * 1024
    info = audit_wav_file(wav)
    base = wav.delete_suffix(".wav")
    documents = load_take_documents(base)
    provenance = documents.fetch("provenance").first
    raise ArgumentError, "not a Dilla render" unless provenance["engine"] == "dilla"
    digest = verify_take_receipts(wav, provenance, documents)
    quality = documents.fetch("quality").first
    session = documents.fetch("session").first
    metrics = quality.slice("peak_dbfs", "rms_dbfs", "crest_db", "lufs_estimate", "clipped_samples", "peak_basis")
    { "path" => wav, "sha256" => digest, "duration_s" => info.fetch("duration_s"),
      "metrics" => metrics, "stem_energy_share" => quality["stem_energy_share"],
      "form" => session.dig("composition", "form") || "unchanged",
      "composition" => session["composition"], "seed" => session["seed"],
      "listening" => provenance.dig("human_acceptance", "sha256") == digest ?
        provenance.dig("human_acceptance", "listening") : "not_reviewed",
      "reviewed_sha256" => provenance.dig("human_acceptance", "sha256") }
  rescue JSON::ParserError => error
    raise ArgumentError, "invalid take receipt: #{error.message}"
  end

  def load_take_documents(base)
    %w[provenance quality session].to_h do |kind|
      file = "#{base}.#{kind}.json"
      unless File.file?(file) && !File.symlink?(file) && File.size(file) <= 2 * 1024 * 1024
        raise ArgumentError, "missing or unsafe #{kind} receipt"
      end
      bytes = File.binread(file)
      parsed = JSON.parse(bytes)
      raise ArgumentError, "invalid #{kind} receipt" unless parsed.is_a?(Hash)
      [kind, [parsed, bytes]]
    end
  end

  def verify_take_receipts(wav, provenance, documents)
    digest = Digest::SHA256.file(wav).hexdigest
    unless provenance.dig("render", "sha256") == digest &&
           provenance.dig("render", "bytes") == File.size(wav)
      raise ArgumentError, "WAV does not match its receipt"
    end
    %w[quality session].each do |kind|
      bytes = documents.fetch(kind).last
      unless provenance.dig("files", kind, "sha256") == Digest::SHA256.hexdigest(bytes) &&
             provenance.dig("files", kind, "bytes") == bytes.bytesize
        raise ArgumentError, "#{kind} does not match its receipt"
      end
    end
    digest
  end

  # Cross-engine evidence is measured from the same PCM format, not from
  # self-reported render metrics. This does not weaken the strict receipt audit.
  def compare_engine_audio(paths)
    raise ArgumentError, "battle needs two to eight WAVs" unless paths.is_a?(Array) && paths.length.between?(2, 8)
    takes = paths.map { |path| engine_take_metrics(path) }
    target = takes.reject { |take| take["silent"] }.map { |take| take["rms_dbfs"] }.min
    takes.each { |take| take["suggested_playback_gain_db"] = (target - take["rms_dbfs"]).round(2) if target && !take["silent"] }
    { "takes" => takes, "selection" => "AWAITING_OPERATOR", "level_basis" => "PCM RMS, not LUFS",
      "criteria" => { "emotion" => 25, "groove" => 20, "harmony" => 20, "timbre" => 15, "arrangement" => 10, "mix" => 10 },
      "note" => "No audio altered or auditioned; filenames and engine identity must be hidden during listening." }
  end

  def engine_take_metrics(path)
    wav = File.expand_path(path.to_s)
    raise ArgumentError, "unsafe or oversized WAV" unless File.file?(wav) && !File.symlink?(wav) && File.size(wav) <= 512 * 1024 * 1024
    info = audit_wav_file(wav)
    raise ArgumentError, "battle expects 16-bit mono/stereo PCM" unless info["bits_per_sample"] == 16 && [1, 2].include?(info["channels"]) && info["block_align"] == info["channels"] * 2 && info["sample_rate"].positive? && info["byte_rate"] == info["sample_rate"] * info["block_align"]
    pcm = scan_pcm_energy(wav)
    raise ArgumentError, "empty PCM" if pcm[:count].zero?

    db = ->(v) { (20 * Math.log10([v, 1e-9].max)).round(2) }
    rms = Math.sqrt(pcm[:energy].to_f / pcm[:count]) / 32_768
    { "path" => wav, "sha256" => pcm[:digest], "duration_s" => info["duration_s"],
      "sample_rate" => info["sample_rate"], "peak_dbfs" => db.call(pcm[:peak] / 32_768.0),
      "rms_dbfs" => db.call(rms), "crest_db" => db.call(pcm[:peak] / 32_768.0 / [rms, 1e-9].max),
      "full_scale_samples" => pcm[:clipped], "silent" => pcm[:peak].zero? }
  end

  def scan_pcm_energy(wav)
    peak = energy = count = clipped = 0
    digest = Digest::SHA256.new
    File.open(wav, "rb") do |file|
      digest.update(file.read(44))
      while (chunk = file.read(65_536))
        digest.update(chunk)
        chunk.unpack("s<*").each do |sample|
          peak = [peak, sample.abs].max
          energy += sample * sample
          count += 1
          clipped += 1 if sample == -32_768 || sample == 32_767
        end
      end
    end
    { peak: peak, energy: energy, count: count, clipped: clipped, digest: digest.hexdigest }
  end

  def compare_takes(paths)
    unless paths.is_a?(Array) && paths.length.between?(2, 8)
      raise ArgumentError, "compare needs two to eight WAV takes"
    end
    takes = paths.map { |path| read_take_evidence(path) }
    levels = takes.map { |take| take.dig("metrics", "lufs_estimate") }
    if levels.all? { |value| value.is_a?(Numeric) && value.finite? }
      target = levels.min
      takes.each_with_index { |take, index| take["suggested_playback_gain_db"] = (target - levels[index]).round(1) }
    end
    { "takes" => takes, "selection" => "AWAITING_OPERATOR",
      "note" => "Estimated level-matching gains are suggestions only; no audio was changed or auditioned. Compare motif, groove, arrangement, timbre and defects by listening." }
  end

  # Only the explicit CLI action records a human decision. Never change the
  # audio or its quality/session receipts; retain prior human decisions.
  def record_listening_review(path, decision:, sha256:)
    raise ArgumentError, "decision must be approve or reject" unless %w[approve reject].include?(decision)
    raise ArgumentError, "expected an explicit WAV SHA-256" unless sha256.to_s.match?(/\A[0-9a-f]{64}\z/)
    wav = File.expand_path(path.to_s)
    receipt = "#{wav.delete_suffix(".wav")}.provenance.json"
    raise ArgumentError, "missing or unsafe provenance" unless File.file?(receipt) && !File.symlink?(receipt)
    File.open(receipt, File::RDONLY | File::NOFOLLOW) do |file|
      review_receipt_locked(file, wav, receipt, decision, sha256)
    end
  end

  def review_receipt_locked(file, wav, receipt, decision, sha256)
    file.flock(File::LOCK_EX)
    stat = file.stat
    unless stat.file? && stat.uid == Process.uid && stat.nlink == 1 && stat.size <= 2 * 1024 * 1024
      raise ArgumentError, "provenance must be singly-linked and owned by the operator"
    end
    evidence = read_take_evidence(wav)
    raise ArgumentError, "reviewed WAV hash differs" unless evidence.fetch("sha256") == sha256
    provenance = JSON.parse(file.read)
    raise ArgumentError, "provenance changed" unless provenance.dig("render", "sha256") == sha256
    history = review_history(provenance)
    event = build_review_event(decision, sha256)
    verify_review_identity!(receipt, stat)
    provenance["human_acceptance"] = event.merge("history" => history + [event])
    Dilla.atomic_write(receipt, JSON.pretty_generate(provenance))
    event
  end

  def review_history(provenance)
    previous = provenance.fetch("human_acceptance", {})
    history = Array(previous["history"])
    raise ArgumentError, "listening review history limit reached" if history.length >= 128

    history
  end

  def build_review_event(decision, sha256)
    { "listening" => decision == "approve" ? "approved" : "rejected",
      "reviewer" => "operator", "reviewed_at" => Time.now.utc.iso8601, "sha256" => sha256 }
  end

  def verify_review_identity!(receipt, stat)
    current = File.lstat(receipt)
    return if current.file? && !current.symlink? && [current.dev, current.ino] == [stat.dev, stat.ino]

    raise ArgumentError, "provenance changed during review"
  end

  def audit_render(path, overwrite: false)
    wav_path = File.expand_path(path.to_s)
    raise ArgumentError, "audit expects a .wav file" unless wav_path.match?(/\.wav\z/i)
    raise ArgumentError, "rendered WAV not found: #{wav_path}" unless File.file?(wav_path)

    base = wav_path.sub(/\.wav\z/i, "")
    report_path = "#{base}.audit.json"
    refuse_existing_outputs!([ report_path ], overwrite:)
    checks = []
    check = lambda do |name, ok, detail|
      checks << { "name" => name, "state" => (ok ? "PASS" : "FAIL"), "detail" => detail }
    end

    sidecars = audit_sidecars(base, check)
    wav = audit_wav_structure(wav_path, check)
    provenance = sidecars["provenance"]
    audit_render_record(wav_path, wav, provenance, check)
    file_properties, file_records = audit_file_records(provenance, check)
    audit_session_and_quality(sidecars, provenance, wav, check)
    technical_state = checks.all? { |row| row["state"] == "PASS" } ? "PASS" : "FAIL"
    report = audit_report(wav_path, wav, sidecars, provenance, checks, file_properties, file_records, technical_state)
    Dilla.atomic_write(report_path, JSON.pretty_generate(report))
    report.merge("report_path" => report_path)
  end

  def audit_sidecars(base, check)
    sidecars = {}
    %w[quality session provenance].each do |name|
      file = "#{base}.#{name}.json"
      begin
        sidecars[name] = JSON.parse(File.read(file))
        check.call("#{name}_sidecar", true, "#{File.basename(file)} parsed")
      rescue Errno::ENOENT
        check.call("#{name}_sidecar", false, "#{File.basename(file)} is missing")
      rescue JSON::ParserError => error
        check.call("#{name}_sidecar", false, "#{File.basename(file)} is invalid JSON: #{error.message}")
      end
    end
    sidecars
  end

  def audit_wav_structure(wav_path, check)
    wav = begin
      audit_wav_file(wav_path)
    rescue StandardError => error
      check.call("wav_structure", false, "#{error.class}: #{error.message}")
      nil
    end
    if wav
      check.call(
        "wav_structure", true,
        "RIFF/WAVE PCM #{wav.fetch("channels")}ch #{wav.fetch("sample_rate")}Hz " \
          "#{wav.fetch("bits_per_sample")}-bit; #{wav.fetch("duration_s")}s"
      )
      delivery_format = wav.values_at("format", "channels", "sample_rate", "bits_per_sample")
      check.call(
        "wav_delivery_format", delivery_format == [1, 2, SAMPLE_RATE, 16],
        "expected stereo 44.1 kHz 16-bit PCM"
      )
    end
    wav
  end

  def audit_render_record(wav_path, wav, provenance, check)
    render_record = provenance.is_a?(Hash) ? provenance["render"] : nil
    if wav && render_record.is_a?(Hash)
      digest = Digest::SHA256.file(wav_path).hexdigest
      check.call(
        "wav_sha256", digest == render_record["sha256"],
        "actual #{digest}; recorded #{render_record["sha256"]}"
      )
      check.call(
        "wav_bytes", File.size(wav_path) == render_record["bytes"].to_i,
        "actual #{File.size(wav_path)}; recorded #{render_record["bytes"]}"
      )
      recorded_path = render_record["wav"].to_s
      check.call(
        "wav_path", File.expand_path(recorded_path) == wav_path,
        "recorded #{recorded_path}; inspected #{wav_path}"
      )
    else
      check.call("provenance_render_record", false, "provenance render record is unavailable")
    end
  end

  def audit_file_records(provenance, check)
    file_records = provenance.is_a?(Hash) && provenance["files"].is_a?(Hash) ? provenance["files"] : {}
    file_properties = {}
    file_records.each do |kind, record|
      file_path = record.is_a?(Hash) ? record["path"].to_s : ""
      exists = !file_path.empty? && File.file?(file_path)
      check.call("#{kind}_file", exists, (exists ? file_path : "#{kind} path is missing"))
      next unless exists

      check.call(
        "#{kind}_bytes", File.size(file_path) == record["bytes"].to_i,
        "actual #{File.size(file_path)}; recorded #{record["bytes"]}"
      )
      digest = Digest::SHA256.file(file_path).hexdigest
      check.call("#{kind}_sha256", digest == record["sha256"], "actual #{digest}; recorded #{record["sha256"]}")
      file_properties.merge!(audit_file_structure(kind, file_path, check))
    end
    [file_properties, file_records]
  end

  def audit_file_structure(kind, file_path, check)
    if kind == "midi"
      begin
        midi = audit_midi_file(file_path)
        check.call(
          "midi_structure", true,
          "SMF format #{midi.fetch("format")}; #{midi.fetch("tracks")} track(s); #{midi.fetch("ppqn")} PPQN"
        )
        { "midi" => midi }
      rescue StandardError => error
        check.call("midi_structure", false, "#{error.class}: #{error.message}")
        {}
      end
    elsif kind == "mp3"
      begin
        header = File.binread(file_path, 3)
        format = header.start_with?("ID3") ? "ID3" : "MPEG frame sync"
        check.call("mp3_frame", true, "MP3 frame sync or ID3 header found")
        { "mp3" => { "header" => format } }
      rescue StandardError => error
        check.call("mp3_frame", false, "#{error.class}: #{error.message}")
        {}
      end
    else
      {}
    end
  end

  def audit_session_and_quality(sidecars, provenance, wav, check)
    session = sidecars["session"]
    quality = sidecars["quality"]
    if session.is_a?(Hash) && provenance.is_a?(Hash)
      check.call("seed", session["seed"].is_a?(Integer) && session["seed"] == provenance["seed"],
                 "session seed #{session["seed"].inspect}; provenance seed #{provenance["seed"].inspect}")
      check.call("arrangement", session["progression"].is_a?(Hash) && session["bars"].to_i.positive?,
                 "progression #{session.dig("progression", "id").inspect}; bars #{session["bars"].inspect}")
    else
      check.call("session_provenance", false, "session or provenance data is unavailable")
    end
    if quality.is_a?(Hash)
      metrics = %w[duration_s peak_dbfs rms_dbfs crest_db lufs_estimate]
      complete = metrics.all? { |key| quality[key].is_a?(Numeric) && quality[key].finite? }
      measured = metrics.select { |key| quality[key].is_a?(Numeric) }.join(", ")
      check.call("quality_metrics", complete, "measured #{measured}")
      if wav && quality["duration_s"].is_a?(Numeric)
        check.call("quality_duration", (quality["duration_s"] - wav["duration_s"]).abs <= 0.02,
                   "WAV #{wav["duration_s"]}s; quality report #{quality["duration_s"]}s")
      end
    else
      check.call("quality_metrics", false, "quality sidecar is unavailable")
    end
  end

  # A machine check cannot certify the sound, so the report keeps delivery
  # inconclusive until a human records the audition in the session workflow.
  MANUAL_AUDITION = {
    "status" => "NOT_PERFORMED",
    "note" => "Technical checks do not establish that the render sounds good.",
    "checklist" => [
      "Groove and microtiming feel intentional across the full arrangement",
      "Harmony, bass and melody work together; no unwanted clashes",
      "Kick, sub and bass translate without masking or uncontrolled peaks",
      "Transitions, fills and section changes feel deliberate rather than abrupt",
      "No clicks, clipping, dropouts, harsh artefacts or unintended silence",
      "Stereo image and tonal balance remain acceptable at normal and low playback levels"
    ]
  }.freeze

  def audit_audio_block(wav_path, wav)
    return unless wav

    {
      "path" => wav_path, "sha256" => Digest::SHA256.file(wav_path).hexdigest,
      "bytes" => File.size(wav_path), "sample_rate" => wav["sample_rate"],
      "channels" => wav["channels"], "bits_per_sample" => wav["bits_per_sample"],
      "duration_s" => wav["duration_s"]
    }
  end

  def audit_session_block(session)
    return unless session

    {
      "seed" => session["seed"], "progression" => session.dig("progression", "id"),
      "bpm" => session.dig("progression", "bpm"), "bars" => session["bars"],
      "arrangement" => session["arrangement"], "performer" => session.dig("performer", "id"),
      "drums" => session["drums"], "groove_profile" => session["groove_profile"]
    }
  end

  def audit_report(wav_path, wav, sidecars, provenance, checks, file_properties, file_records, technical_state)
    session = sidecars["session"]
    quality = sidecars["quality"]
    {
      "schema_version" => 1,
      "created_at" => Time.now.utc.iso8601,
      "technical_state" => technical_state,
      "state" => (technical_state == "PASS" ? "INCONCLUSIVE" : "FAIL"),
      "audio" => audit_audio_block(wav_path, wav),
      "session" => audit_session_block(session),
      "quality" => quality && quality.slice("peak_dbfs", "rms_dbfs", "crest_db", "lufs_estimate", "stem_energy_share", "clipped_samples", "peak_basis"),
      "recorded_listening" => provenance.is_a?(Hash) ? provenance["human_acceptance"] : nil,
      "files" => file_records.transform_values do |record|
        record.is_a?(Hash) ? record.slice("path", "bytes", "sha256") : {}
      end,
      "file_properties" => file_properties,
      "checks" => checks,
      "manual_audition" => MANUAL_AUDITION
    }
  end

  def audit_midi_file(path)
    data = File.binread(path)
    raise "MIDI header is missing" unless data.byteslice(0, 4) == "MThd"
    header_length = data.byteslice(4, 4).unpack1("N")
    raise "MIDI header length is not six bytes" unless header_length == 6
    format, tracks, ppqn = data.byteslice(8, 6).unpack("nnn")
    valid_format = [0, 1].include?(format) && tracks.positive? && ppqn.positive?
    raise "unsupported MIDI format or empty track list" unless valid_format
    cursor = 14
    tracks.times do
      raise "MIDI track chunk is missing" unless data.byteslice(cursor, 4) == "MTrk"
      length = data.byteslice(cursor + 4, 4).unpack1("N")
      cursor += 8 + length
      raise "MIDI track chunk is truncated" if cursor > data.bytesize
    end
    raise "unexpected bytes after MIDI tracks" unless cursor == data.bytesize

    { "format" => format, "tracks" => tracks, "ppqn" => ppqn }
  end

  def audit_wav_file(path)
    header = File.binread(path, 44)
    raise "WAV header is shorter than 44 bytes" unless header.bytesize == 44
    raise "missing RIFF/WAVE signature" unless header.byteslice(0, 4) == "RIFF" && header.byteslice(8, 4) == "WAVE"
    expected_chunks = header.byteslice(12, 4) == "fmt " && header.byteslice(36, 4) == "data"
    raise "unexpected fmt/data chunk layout" unless expected_chunks
    format = header.byteslice(20, 2).unpack1("v")
    channels = header.byteslice(22, 2).unpack1("v")
    sample_rate = header.byteslice(24, 4).unpack1("V")
    byte_rate = header.byteslice(28, 4).unpack1("V")
    block_align = header.byteslice(32, 2).unpack1("v")
    bits = header.byteslice(34, 2).unpack1("v")
    data_bytes = header.byteslice(40, 4).unpack1("V")
    raise "WAV is not PCM" unless format == 1
    raise "invalid WAV byte rate or block alignment" unless byte_rate.positive? && block_align.positive?
    expected_size = File.size(path) == 44 + data_bytes && (data_bytes % block_align).zero?
    raise "WAV data chunk is truncated or has trailing bytes" unless expected_size

    {
      "format" => format, "channels" => channels, "sample_rate" => sample_rate,
      "byte_rate" => byte_rate, "block_align" => block_align, "bits_per_sample" => bits,
      "data_bytes" => data_bytes, "duration_s" => (data_bytes.to_f / byte_rate).round(3)
    }
  end

  def write_quality(base, mix, lufs, stem_shares, duration, plan)
    peak, rms, clipped = measure_stereo_mix(mix)
    total = stem_shares.values.sum
    shares = stem_shares.transform_values { |v| total.positive? ? (v / total).round(3) : 0.0 }
    data = {
      "engine" => "dilla #{VERSION}", "duration_s" => duration.round(2),
      "peak_dbfs" => (20.0 * Math.log10([peak, 1e-9].max)).round(2),
      "rms_dbfs" => (20.0 * Math.log10([rms, 1e-9].max)).round(2),
      "crest_db" => (20.0 * Math.log10([peak, 1e-9].max / [rms, 1e-9].max)).round(2),
      "clipped_samples" => clipped, "peak_basis" => "all stereo samples before PCM quantization; not true peak",
      "lufs_estimate" => lufs.round(1),
      "stem_energy_share" => shares,
      "sonitex" => plan[:sonitex], "swing" => plan[:swing]
    }
    Dilla.atomic_write("#{base}.quality.json", JSON.pretty_generate(data))
    data
  end

  def measure_stereo_mix(mix)
    peak = 0.0
    sum = 0.0
    clipped = 0
    n = mix.l.length
    i = 0
    # Stereo sample peaks must not cancel in the mono sum or disappear
    # between subsampled positions. This is not oversampled true peak.
    while i < n
      left = mix.l[i]
      right = mix.r[i]
      left_peak = left.abs
      right_peak = right.abs
      peak = left_peak if left_peak > peak
      peak = right_peak if right_peak > peak
      clipped += 1 if left_peak > 1.0
      clipped += 1 if right_peak > 1.0
      sum += left * left + right * right
      i += 1
    end
    [peak, Math.sqrt(sum / [n * 2, 1].max), clipped]
  end

  def write_session(base, plan, performer, events, sample_report, seed: nil)
    data = {
      "engine" => "dilla #{VERSION}", "seed" => seed,
      "progression" => plan[:progression].slice("id", "title", "key", "bpm", "loop_bars", "chords", "source", "sample_provenance"),
      "arrangement" => plan[:arrangement],
      "drums" => plan[:drums], "groove_profile" => plan[:profile], "groove_scale" => plan[:groove_scale],
      "kit" => plan[:kit], "voice" => plan[:voice], "rig" => plan[:rig], "bars" => plan[:bars],
      "performer" => performer.slice("id", "name"),
      "event_counts" => events.transform_values(&:length),
      "composition" => CompositionForm.evidence(events, bars: plan[:bars], bar_seconds: 240.0 / plan[:bpm], form: plan[:form]),
      "sample_flip" => sample_report
    }
    Dilla.atomic_write("#{base}.session.json", JSON.pretty_generate(data))
    data
  end

  def artifact_record(path)
    return unless path && File.file?(path)

    expanded = File.expand_path(path)
    { "path" => expanded, "bytes" => File.size(expanded), "sha256" => Digest::SHA256.file(expanded).hexdigest }
  end

  def write_provenance(
    base, opts, plan, performer, wav_path, session, quality, seed: nil, midi_path: nil, mp3_path: nil
  )
    sample_source = opts.sample_loop || ENV["SAMPLE_LOOP"]
    data = {
      "engine" => "dilla", "version" => VERSION,
      "created_at" => Time.now.utc.iso8601,
      "ruby" => RUBY_VERSION,
      "ruby_engine" => RUBY_ENGINE,
      "ruby_platform" => RUBY_PLATFORM,
      "execution" => execution_record(opts),
      "seed" => seed || opts.seed || "random",
      "performer" => performer["id"],
      "source" => source_record(opts, plan, sample_source, sample_record(sample_source)),
      "human_acceptance" => {
        "listening" => "not_reviewed",
        "reviewer" => nil,
        "reviewed_at" => nil
      },
      "flags" => flags_record(opts, sample_source),
      "render" => {
        "wav" => wav_path, "duration_s" => quality["duration_s"], "lufs" => quality["lufs_estimate"],
        "bytes" => File.size(wav_path), "sha256" => Digest::SHA256.file(wav_path).hexdigest
      },
      "files" => artifact_files(base, midi_path, mp3_path)
    }
    Dilla.atomic_write("#{base}.provenance.json", JSON.pretty_generate(data))
    data
  end

  def artifact_files(base, midi_path, mp3_path)
    {
      "quality" => artifact_record("#{base}.quality.json"),
      "session" => artifact_record("#{base}.session.json"),
      "midi" => artifact_record(midi_path),
      "mp3" => artifact_record(mp3_path)
    }.compact
  end

  def sample_record(sample_source)
    if sample_source.to_s.empty?
      { "status" => "not_used" }
    else
      sample_path = File.expand_path(sample_source.to_s)
      if File.file?(sample_path) && !File.symlink?(sample_path)
        {
          "status" => "present",
          "path" => sample_path,
          "bytes" => File.size(sample_path),
          "sha256" => Digest::SHA256.file(sample_path).hexdigest
        }
      else
        { "status" => "unavailable", "path" => sample_path }
      end
    end
  end

  def execution_record(opts)
    theory_path = File.join(DATA_DIR, "music_theory.json")
    engine_sources = [
      SCRIPT_PATH,
      File.join(ENGINE_ROOT, "lib", "analog_synth.rb"),
      *Dir[File.join(DATA_DIR, "*.{json,yml}")].sort
    ].uniq
    {
      "mode" => opts.mode.to_s,
      "style" => opts.style.to_s,
      "renderer_path" => SCRIPT_PATH,
      "renderer_sha256" => Digest::SHA256.file(SCRIPT_PATH).hexdigest,
      "music_theory_path" => theory_path,
      "music_theory_sha256" => Digest::SHA256.file(theory_path).hexdigest,
      "engine_sources" => engine_sources.to_h do |source_path|
        [source_path.delete_prefix("#{ENGINE_ROOT}/"), {
          "path" => source_path,
          "sha256" => Digest::SHA256.file(source_path).hexdigest
        }]
      end
    }
  end

  def source_record(opts, plan, sample_source, sample_record)
    {
      "progression_id" => plan[:progression]["id"],
      "progression_tier" => plan[:progression]["source"] || "engine",
      "sample_rights_status" => sample_source.to_s.empty? ? "not_used" : "operator_attestation_required",
      "sample" => sample_record
    }
  end

  def flags_record(opts, sample_source)
    {
      "out" => opts.out, "progression" => opts.progression, "drums" => opts.drums,
      "midi" => opts.midi, "midi_out" => opts.midi_out, "mp3" => opts.mp3,
      "video" => opts.video, "foley" => opts.foley, "audition" => opts.extra["audition"] == true,
      "profile" => opts.profile, "groove" => opts.groove, "bpm" => opts.bpm, "bars" => opts.bars, "form" => opts.form,
      "kit" => opts.kit, "voice" => opts.voice, "rig" => opts.rig, "sonitex" => opts.sonitex,
      "sonitex_instances" => opts.sonitex_instances, "vcs" => opts.vcs,
      "drum_balance" => opts.drum_balance, "chord_balance" => opts.chord_balance,
      "sample_loop" => sample_source,
      "sample_vol" => opts.sample_vol || ENV["SAMPLE_LOOP_VOL"],
      "sample_weight" => opts.sample_weight || ENV["SAMPLE_LOOP_WEIGHT"],
      "sample_slices" => opts.sample_slices
    }
  end

  # Re-render only the lossless WAV master from a pinned provenance record.
  # External sample decoding, MP3 encoding and video output are deliberately
  # excluded until their executable versions are part of the receipt.
  def reproduce_render(provenance_path, out:, overwrite: false)
    provenance = read_pinned_provenance(provenance_path)
    execution = verify_engine_pins!(provenance)
    seed = replay_seed(provenance)
    base = File.expand_path(provenance_path.to_s).delete_suffix(".provenance.json")
    verify_sidecar_bytes!(base, provenance)
    session, quality = read_replay_session(base, provenance, seed)
    render_path, render_record = verify_original_wav!(base, provenance)
    output_path = replay_output_path!(out, render_path)
    original_mode = replay_mode!(provenance, execution)
    opts = Options.new
    replay_mix_options(opts, provenance, execution, session, quality, seed)
    replay_output_options(opts, output_path, overwrite)

    result = original_mode == "showcase" ? showcase(opts) : render(opts)
    replay_receipt(render_path, render_record, result)
  rescue JSON::ParserError => error
    raise ArgumentError, "reproduce found invalid JSON: #{error.message}"
  rescue KeyError => error
    raise ArgumentError, "reproduce provenance is incomplete: #{error.message}"
  rescue TypeError, ArgumentError => error
    raise error if error.message.start_with?("reproduce ")

    raise ArgumentError, "reproduce could not validate take: #{error.message}"
  end

  # A byte match proves deterministic output only; it never certifies quality.
  def replay_receipt(render_path, render_record, result)
    actual_digest = Digest::SHA256.file(result.fetch(:wav)).hexdigest
    expected_digest = render_record.fetch("sha256").to_s
    {
      "schema" => "dilla.replay.v1",
      "state" => (actual_digest == expected_digest ? "BYTE_MATCH" : "BYTE_MISMATCH"),
      "original_sha256" => expected_digest,
      "reproduced_sha256" => actual_digest,
      "original_wav" => render_path,
      "reproduced_wav" => result.fetch(:wav),
      "listening" => "NOT_REVIEWED",
      "note" => "A byte match proves deterministic output only; it does not establish musical quality, rights or listening acceptance."
    }
  end

  # Admission of the pinned provenance record itself: path safety, size and
  # engine/version/runtime identity, before any content is trusted.
  def read_pinned_provenance(provenance_path)
    source_path = File.expand_path(provenance_path.to_s)
    suffix = ".provenance.json"
    raise ArgumentError, "reproduce expects a .provenance.json file" unless source_path.end_with?(suffix)
    raise ArgumentError, "provenance file is missing or unsafe" unless File.file?(source_path) && !File.symlink?(source_path)
    raise ArgumentError, "provenance file exceeds 2 MiB" if File.size(source_path) > 2 * 1024 * 1024

    provenance = JSON.parse(File.read(source_path))
    raise ArgumentError, "provenance root must be a JSON object" unless provenance.is_a?(Hash)
    raise ArgumentError, "unsupported provenance engine" unless provenance["engine"] == "dilla"
    raise ArgumentError, "provenance version does not match Dilla #{VERSION}" unless provenance["version"] == VERSION
    unless provenance["ruby"] == RUBY_VERSION && provenance["ruby_engine"] == RUBY_ENGINE &&
           provenance["ruby_platform"] == RUBY_PLATFORM
      raise ArgumentError, "Ruby runtime or platform differs from the original render"
    end
    provenance
  end

  # The renderer source inventory and its pinned digests decide whether the
  # current engine can replay the take at all.
  def verify_engine_pins!(provenance)
    execution = provenance["execution"]
    raise ArgumentError, "provenance execution record is missing" unless execution.is_a?(Hash)
    engine_sources = execution["engine_sources"]
    raise ArgumentError, "provenance engine-source map is missing" unless engine_sources.is_a?(Hash)
    current_sources = current_engine_sources
    unless engine_sources.keys.sort == current_sources.keys.sort
      raise ArgumentError, "renderer source inventory changed; this take cannot be replayed by the current engine"
    end
    current_sources.each do |relative, digest|
      recorded = engine_sources.fetch(relative)
      unless recorded.is_a?(Hash) && recorded["sha256"] == digest
        raise ArgumentError, "renderer source changed: #{relative}"
      end
    end
    renderer_digest = Digest::SHA256.file(SCRIPT_PATH).hexdigest
    raise ArgumentError, "renderer fingerprint mismatch" unless execution["renderer_sha256"] == renderer_digest
    theory_digest = Digest::SHA256.file(File.join(DATA_DIR, "music_theory.json")).hexdigest
    raise ArgumentError, "music-theory fingerprint mismatch" unless execution["music_theory_sha256"] == theory_digest
    execution
  end

  def current_engine_sources
    paths = [SCRIPT_PATH, File.join(ENGINE_ROOT, "lib", "analog_synth.rb"), *Dir[File.join(DATA_DIR, "*.{json,yml}")].sort].uniq
    paths.to_h { |path| [path.delete_prefix("#{ENGINE_ROOT}/"), Digest::SHA256.file(path).hexdigest] }
  end

  # Sample-based renders are not replayable until their decoder and rights
  # attestation are pinned, so the source record must declare none was used.
  def replay_seed(provenance)
    seed = Integer(provenance.fetch("seed"))
    source = provenance["source"]
    raise ArgumentError, "source record is missing" unless source.is_a?(Hash)
    sample = source["sample"]
    unless sample.is_a?(Hash) && sample["status"] == "not_used" &&
           source["sample_rights_status"] == "not_used"
      raise ArgumentError, "sample-based renders are not replayable yet: the sample decoder version and rights attestation are not pinned"
    end
    seed
  end

  # The session and quality sidecars must still be the exact bytes this
  # provenance was written with before any parameter is read from them.
  def verify_sidecar_bytes!(base, provenance)
    session_path = "#{base}.session.json"
    quality_path = "#{base}.quality.json"
    records = provenance["files"]
    raise ArgumentError, "provenance artifact hashes are missing; legacy take cannot be replayed safely" unless records.is_a?(Hash)

    { "session" => session_path, "quality" => quality_path }.each do |kind, path|
      record = records[kind]
      unless record.is_a?(Hash) && record["path"].to_s != "" &&
             File.basename(record["path"].to_s) == File.basename(path) &&
             File.file?(path) && !File.symlink?(path)
        raise ArgumentError, "#{kind} sidecar is missing or not bound to this take"
      end
      raise ArgumentError, "#{kind} sidecar byte count changed" unless File.size(path) == record["bytes"].to_i
      raise ArgumentError, "#{kind} sidecar digest changed" unless Digest::SHA256.file(path).hexdigest == record["sha256"]
    end
  end

  def read_replay_session(base, provenance, seed)
    session = JSON.parse(File.read("#{base}.session.json"))
    quality = JSON.parse(File.read("#{base}.quality.json"))
    raise ArgumentError, "session sidecar must be a JSON object" unless session.is_a?(Hash)
    raise ArgumentError, "quality sidecar must be a JSON object" unless quality.is_a?(Hash)
    progression = session["progression"]
    required_session = %w[drums groove_profile kit voice rig]
    unless progression.is_a?(Hash) && progression["id"].is_a?(String) &&
           required_session.all? { |key| session[key].is_a?(String) && !session[key].empty? } &&
           session["bars"].to_i.positive? && session["groove_scale"].is_a?(Numeric) && session["groove_scale"].finite?
      raise ArgumentError, "session is missing effective render parameters"
    end
    raise ArgumentError, "session seed differs from provenance" unless session["seed"] == seed
    source = provenance["source"]
    raise ArgumentError, "session progression differs from provenance" unless
      session.dig("progression", "id") == source["progression_id"]
    raise ArgumentError, "session performer differs from provenance" unless
      session.dig("performer", "id") == provenance["performer"]
    [session, quality]
  end

  # The original WAV must still exist, unmodified, beside its provenance.
  def verify_original_wav!(base, provenance)
    render_path = "#{base}.wav"
    render_record = provenance["render"]
    raise ArgumentError, "original WAV record is missing" unless render_record.is_a?(Hash)
    unless render_record["sha256"].to_s.match?(/\A[a-f0-9]{64}\z/) && render_record["bytes"].to_i.positive?
      raise ArgumentError, "original WAV record has an invalid digest or byte count"
    end
    unless File.basename(render_record["wav"].to_s) == File.basename(render_path) &&
           File.file?(render_path) && !File.symlink?(render_path)
      raise ArgumentError, "original WAV is missing or not adjacent to its provenance"
    end
    raise ArgumentError, "original WAV byte count changed" unless File.size(render_path) == render_record["bytes"].to_i
    raise ArgumentError, "original WAV digest changed" unless
      Digest::SHA256.file(render_path).hexdigest == render_record["sha256"]
    [render_path, render_record]
  end

  def replay_output_path!(out, render_path)
    output_path = File.expand_path(out.to_s)
    raise ArgumentError, "reproduce requires a new .wav output path" unless output_path.match?(/\.wav\z/i)
    raise ArgumentError, "reproduce output must not replace the original take" if output_path == render_path
    if File.exist?(output_path) && File.identical?(output_path, render_path)
      raise ArgumentError, "reproduce output is the original take (including a hard link)"
    end
    output_path
  end

  def replay_mode!(provenance, execution)
    flags = provenance["flags"]
    raise ArgumentError, "original render flags are missing" unless flags.is_a?(Hash)
    original_mode = execution["mode"].to_s
    unless %w[render random showcase].include?(original_mode)
      raise ArgumentError, "reproduce supports render, random and showcase modes; found #{original_mode.inspect}"
    end
    original_mode
  end

  def replay_mix_options(opts, provenance, execution, session, quality, seed)
    flags = provenance["flags"]
    opts.mode = :render
    opts.style = execution.fetch("style").to_s
    opts.progression = session.dig("progression", "id")
    opts.drums = session["drums"] unless progression_by_ref(opts.progression)["drum_grid"]
    opts.profile = session["groove_profile"]
    opts.groove = session["groove_scale"].to_s
    opts.bpm = flags["bpm"]
    opts.bars = session["bars"].to_s
    opts.kit = session["kit"]
    opts.voice = session["voice"]
    opts.rig = session["rig"]
    opts.sonitex = flags["sonitex"] || quality["sonitex"]
    opts.sonitex_instances = (flags["sonitex_instances"] || 1).to_s
    opts.vcs = flags["vcs"]
    opts.drum_balance = flags["drum_balance"]
    opts.chord_balance = flags["chord_balance"]
    opts.seed = seed.to_s
    # Keep the original RNG consumption: an implicit performer must be picked
    # from the same seeded stream; an explicitly selected performer stays fixed.
    opts.performer = flags["performer"] unless flags["performer"].nil?
    opts.foley = flags["foley"] == true
    opts.form = flags["form"]
    opts.extra["audition"] = flags["audition"] == true
  end

  # Replay emits the lossless WAV only, so replay inputs stay explicit.
  def replay_output_options(opts, output_path, overwrite)
    opts.out = output_path
    opts.sample_loop = "" # suppress ambient SAMPLE_LOOP so replay inputs stay explicit
    opts.sample_vol = nil
    opts.sample_weight = nil
    opts.sample_slices = nil
    opts.midi = false
    opts.midi_out = nil
    opts.mp3 = false
    opts.video = false
    opts.overwrite = overwrite
  end
end

module Dilla
  module_function

  URL_RE = %r{https?://}i.freeze

  # reference

  # Learns from a rights-cleared recording. Source acquisition is optional;
  # the spectral measurement itself is Ruby + standard library and mix-only.
  # Stem separation was removed from the runtime rather than keeping a hidden
  # Python/Demucs dependency in a supposedly Ruby-only Studio.
  def reference(opts)
    source = opts.source
    style = %w[j_dilla industrial_techno general].include?(opts.style) ? opts.style : "j_dilla"
    require_relative File.join("..", "repligen", "output_paths")
    root = Studio::OutputPaths.reference_root
    stamp = Time.now.utc.strftime("%Y%m%dT%H%M%SZ")
    workspace = File.join(root, "analysis-#{stamp}")
    FileUtils.mkdir_p(File.join(workspace, "source"))

    wav, meta = acquire_audio(source, workspace, opts)
    return unless wav

    warn "dilla reference: using bounded, dependency-free Ruby mix analysis"
    warn "dilla reference: --no-stems is retained for compatibility; stem separation is not run" if opts.no_stems

    features_path = File.join(workspace, "features.json")
    ok = run_analyzer(wav, nil, features_path, opts)
    abort "dilla reference: analyzer failed" unless ok

    features = JSON.parse(File.read(features_path))
    profile = build_profile(features, meta, style, wav, nil)
    profile_path = publish_reference_profile(root, style, profile, features_path)

    f = profile["features"]
    puts format("reference %s: %s - %.1f BPM (conf %.2f), key %s, density %.1f/bar, offbeat %.2f, spread %.1f ms, swing %.2f, drums %.0f%%, harmony %.0f%%; profile -> %s",
                style, meta["title"], profile["target_bpm"], f["bpm_confidence"], profile.dig("analysis", "key"),
                f["onset_density_per_bar"], f["offbeat_onset_share"], f["timing_spread_ms"], f["swing_ratio"],
                f["drums_energy_share"] * 100, f["other_energy_share"] * 100, profile_path)
  end

  def publish_reference_profile(root, style, profile, features_path)
    profile_dir = File.join(root, "profiles", style)
    FileUtils.mkdir_p(profile_dir)
    profile_path = File.join(profile_dir, "latest_profile.json")
    Dilla.atomic_write(profile_path, JSON.pretty_generate(profile))
    Dilla.atomic_write(File.join(root, "active_style.json"), JSON.generate("style_key" => style, "updated_at" => Time.now.utc.iso8601))
    Dilla.atomic_write(File.join(profile_dir, "features.json"), File.binread(features_path), binary: true)
    profile_path
  end

  def acquire_audio(source, workspace, opts)
    if source.match?(URL_RE)
      acquire_remote_audio(source, workspace, opts)
    else
      acquire_local_audio(source, workspace, opts)
    end
  end

  def acquire_remote_audio(source, workspace, opts)
    ytdlp = find_ytdlp or abort "dilla reference: yt-dlp executable is not installed"
    ffmpeg = which("ffmpeg") or abort "dilla reference: ffmpeg executable is required for URL acquisition"
    title = fetch_ytdlp_title(ytdlp, source)

    out_template = File.join(workspace, "source", "reference.%(ext)s")
    cmd = [ytdlp, "--no-playlist", "-f", "bestaudio", "-x", "--audio-format", "wav",
           "--ffmpeg-location", ffmpeg, "-o", out_template]
    # Authentication remains operator-supplied; cookies are never read from
    # guessed browser profiles or included in logs.
    cookies = ENV["DILLA_YT_COOKIES"].to_s.strip
    browser = ENV["DILLA_YT_BROWSER"].to_s.strip
    cmd.concat(["--cookies", cookies]) unless cookies.empty?
    cmd.concat(["--cookies-from-browser", browser]) unless browser.empty?
    target_duration = opts.max_duration && opts.max_duration.to_f.positive? ? opts.max_duration.to_f : Studio::DillaReference::Analyzer::MAX_SECONDS
    cmd.concat(["--download-sections", "*0-#{target_duration.ceil}", "--force-keyframes-at-cuts"])
    cmd << source
    warn "dilla reference: pulling source through yt-dlp"
    out, err, status = Studio::Subprocess.capture3(*cmd, timeout: 900)
    abort "dilla reference: yt-dlp failed:\n#{err.lines.last(6).join.strip}\n#{out.lines.last(2).join.strip}" unless status.success?
    wav = Dir[File.join(workspace, "source", "reference.*")].find { |candidate| candidate.end_with?(".wav") }
    abort "dilla reference: yt-dlp produced no WAV" unless wav
    [wav, { "title" => (title && !title.empty? ? title : File.basename(source)), "url" => source }]
  end

  def fetch_ytdlp_title(ytdlp, source)
    title = nil
    begin
      title_out, _title_err, status = Studio::Subprocess.capture3(
        ytdlp, "--no-playlist", "--print", "title", source, timeout: 30
      )
      title = title_out.lines.reject { |line| line.strip.empty? }.first.to_s.strip if status.success?
    rescue StandardError
      nil
    end
    title
  end

  def acquire_local_audio(source, workspace, opts)
    path = File.expand_path(source)
    abort "dilla reference: no such audio file: #{source}" unless File.file?(path)
    ffmpeg = which("ffmpeg") or abort "dilla reference: ffmpeg is required to decode this source"
    wav = File.join(workspace, "source", "reference.wav")
    temporary = File.join(workspace, "source", ".reference-#{Process.pid}.tmp.wav")
    target_duration = opts.max_duration && opts.max_duration.to_f.positive? ? opts.max_duration.to_f : Studio::DillaReference::Analyzer::MAX_SECONDS
    command = [ffmpeg, "-hide_banner", "-loglevel", "error", "-y", "-i", path,
               "-t", target_duration.to_s, "-ac", "1", "-ar", "22050", temporary]
    _out, err, status = Studio::Subprocess.capture3(*command, timeout: 300)
    abort "dilla reference: ffmpeg could not decode #{path}: #{err.lines.last(4).join.strip}" unless status.success?
    abort "dilla reference: ffmpeg produced no WAV" unless File.file?(temporary)
    File.rename(temporary, wav)
    [wav, { "title" => File.basename(path), "path" => path }]
  ensure
    File.delete(temporary) if defined?(temporary) && temporary && File.file?(temporary)
  end

  def find_ytdlp
    which("yt-dlp")
  end

  def run_analyzer(wav, _stems_dir, features_path, opts)
    Studio::DillaReference::Analyzer.new.write(
      wav, features_path,
      max_duration: (opts.max_duration if opts.max_duration && opts.max_duration.to_f.positive?)
    )
    true
  rescue Studio::DillaReference::AnalysisError, SystemCallError, IOError => error
    warn "dilla reference: Ruby analyzer failed: #{error.class}: #{error.message}"
    false
  end

  # Maps measured features into the profile schema MASTER's media intent reads:
  # target_bpm, groove_profile and the feature dict drive pattern ranking,
  # pocket scaling and mix balance on the next render. Restored after the
  # Python/Demucs migration dropped the method while reference() and the
  # suite still called it.
  def build_profile(features, meta, style, wav, stems_dir)
    target_bpm = features.fetch("bpm", 90.0).to_f
    spread = features.fetch("timing_spread_ms", 8.0).to_f
    swing = features.fetch("swing_ratio", 0.5).to_f
    offbeat = features.fetch("offbeat_onset_share", 0.5).to_f
    {
      "style_key" => style,
      "target_bpm" => target_bpm.round(1),
      "groove_profile" => measured_groove_profile(spread, swing),
      "features" => profile_features(features, target_bpm, spread, swing, offbeat),
      "analysis" => profile_analysis(features),
      "source" => {
        "title" => meta["title"], "url" => meta["url"], "path" => meta["path"],
        "wav" => wav, "stems_dir" => stems_dir, "duration_s" => features.fetch("duration_s", nil)
      },
      "engine" => { "name" => "dilla", "version" => VERSION },
      "created_at" => Time.now.utc.iso8601
    }
  end

  def measured_groove_profile(spread, swing)
    if swing >= 0.565 && spread > 9.0
      "dilla_shadow"
    elsif swing >= 0.565
      "late_snare"
    elsif spread > 10.5
      "behind_the_beat"
    else
      "dilla_shadow"
    end
  end

  def profile_features(features, target_bpm, spread, swing, offbeat)
    {
      "bpm" => target_bpm.round(2),
      "bpm_confidence" => features.fetch("bpm_confidence", 0.0).to_f.round(3),
      "onset_density_per_bar" => features.fetch("onset_density_per_bar", 8.0).to_f.round(2),
      "offbeat_onset_share" => offbeat.round(3),
      "timing_spread_ms" => spread.round(2),
      "swing_ratio" => swing.round(3),
      "drums_energy_share" => features.fetch("drums_energy_share", 0.25).to_f.round(3),
      "bass_energy_share" => features.fetch("bass_energy_share", 0.2).to_f.round(3),
      "other_energy_share" => features.fetch("other_energy_share", 0.3).to_f.round(3),
      "vocal_energy_share" => features.fetch("vocal_energy_share", 0.0).to_f.round(3),
      "brightness_hz" => features.fetch("brightness_hz", 1500.0).to_f.round(1)
    }
  end

  def profile_analysis(features)
    {
      "key" => features.dig("harmony", "key"),
      "chord_changes" => features.dig("harmony", "chord_changes"),
      "chords" => features.dig("harmony", "chords"),
      "melody" => features.fetch("melody", {}),
      "drum_grid" => features.fetch("drum_grid", {}),
      "sections" => features.fetch("sections", [])
    }
  end

  # industrial techno

  # Concrete shares TRYM's composition principles, not its Web Audio implementation.
  CONCRETE_HAT = [0, 0.25, 0, 0.44, 0, 0.19, 0.11, 0.37, 0, 0.29, 0, 0.46, 0, 0.24, 0].freeze
  CONCRETE_MOTIF = { 1 => [53, 60], 5 => [56, 63], 10 => [55, 60], 13 => [51, 58] }.freeze

  def concrete_events(bpm:, bars:, seed:)
    rng = Random.new(Integer(seed))
    step_s = 60.0 / bpm / 4
    events = []
    bars.times do |bar|
      # A short render auditions the full palette; a long render develops a song.
      position = bar * 128 / bars
      breakdown = bars >= 16 && position.between?(48, 63)
      outro = bars >= 16 && position >= 112
      full = position >= 16 && !breakdown && !outro
      concrete_bar_events(events, bar, position, breakdown, outro, full, step_s, rng)
    end
    events.sort_by(&:time)
  end

  def concrete_bar_events(events, bar, position, breakdown, outro, full, step_s, rng)
    phrase = bar % 8
    16.times do |step|
      tick = bar * 16 + step
      at = tick * step_s
      add = ->(lane, midi, vel, dur = 0.0, offset = 0.0) do
        events << Event.new([at + offset, 0.0].max, dur, lane, midi, vel, nil)
      end
      concrete_drums(add, step, tick, breakdown, outro, full, position, rng)
      bass = { 2 => 41, 6 => 41, 8 => 44, 10 => 41, 14 => (phrase == 7 ? 48 : 39) }[step]
      add.call(:bass, bass, 0.7, step_s * 0.72) if bass && !breakdown
      motif = CONCRETE_MOTIF[step]
      motif = [56, 65] if step == 5 && phrase >= 4
      motif = [55, 63] if step == 13 && phrase % 4 == 3
      motif = [60, 67] if step == 15 && phrase == 7
      if motif && !outro && (!breakdown || [1, 13].include?(step))
        motif.each { |note| add.call(:melody, note, 0.45, step_s * (breakdown ? 2.2 : 0.65)) }
      end
      if step.zero? && (full || breakdown)
        (phrase >= 4 ? [68, 72, 79] : [65, 72, 75]).each { |note| add.call(:chords, note, 0.20, step_s * 12) }
      end
    end
  end

  def concrete_drums(add, step, tick, breakdown, outro, full, position, rng)
    add.call(:kick, nil, 1.0) if !breakdown && step % 4 == 0
    add.call(:kick, nil, 0.40) if !breakdown && !outro && step == 15
    hat = CONCRETE_HAT[tick % CONCRETE_HAT.length]
    add.call(:hat, nil, hat * (0.92 + rng.rand * 0.16), 0.0, 0.0) if hat.positive?
    add.call(:open_hat, nil, 0.5) if !breakdown && step % 4 == 2
    add.call(:snare, nil, step == 12 ? 0.68 : 0.51, 0.0, 0.0) if (full || position.between?(4, 15)) && [4, 12].include?(step)
  end

  def concrete_kick
    phase = 0.0
    Array.new((SAMPLE_RATE * 0.44).round) do |i|
      t = i.to_f / SAMPLE_RATE
      hz = 50 + 105 * Math.exp(-t / 0.023) + 160 * Math.exp(-t / 0.0035)
      phase += 2 * Math::PI * hz / SAMPLE_RATE
      Math.tanh(1.8 * Math.sin(phase)) * 0.76 * [1.0, t / 0.0012].min * Math.exp(-t / 0.125)
    end
  end

  def concrete_tone(event)
    hz = 440.0 * 2.0**((event.midi - 69) / 12.0)
    release = event.lane == :chords ? 0.65 : 0.10
    length = ((event.dur + release) * SAMPLE_RATE).round
    Array.new(length) do |i|
      t = i.to_f / SAMPLE_RATE
      phase = 2 * Math::PI * hz * t
      attack = event.lane == :chords ? 0.12 : 0.003
      envelope = [t / attack, 1.0].min * Math.exp(-[t - event.dur, 0.0].max / (release / 4))
      tone = case event.lane
             when :bass then 0.82 * Math.sin(phase) + 0.12 * Math.sin(phase * 3)
             when :melody then Math.sin(phase + 0.78 * Math.exp(-t / 0.09) * Math.sin(phase * 2.01))
             else 0.7 * Math.sin(phase) + 0.2 * Math.sin(phase * 2.003)
             end
      tone * envelope * event.vel
    end
  end

  def render_concrete(opts)
    bpm = (opts.bpm || 138).to_f.clamp(60.0, 170.0)
    bars = (opts.bars || 16).to_i.clamp(1, 128)
    rng = Rng.new(opts.seed || 42)
    duration = bars * 240.0 / bpm + 2.5
    kit = catalogue.fetch("kits").fetch("kit_break")
    mixer = Mixer.new(duration, catalogue.fetch("rigs").fetch("basement"), rng, bpm: bpm)
    drum = DrumKit.new(kit, rng: Random.new(rng.seed ^ 0xD11A))
    events = concrete_events(bpm: bpm, bars: bars, seed: rng.seed)
    kick = concrete_kick
    { drums: 1.15, sub: 0.20, bass: 0.30, melody: 0.25, chords: 0.15 }.each { |bus, gain| mixer.set_gain(bus, gain) }
    events.each do |ev|
      lane = ev.lane
      bus = %i[bass melody chords].include?(lane) ? lane : :drums
      samples = concrete_lane_samples(ev, lane, kick, drum)
      render_concrete_event!(mixer, ev, lane, bus, samples, kick, bpm)
    end
    mix = concrete_master_chain!(mixer, events)
    concrete_outputs(opts, mix, mixer, duration, bpm, bars, rng)
  end

  def concrete_lane_samples(ev, lane, kick, drum)
    case lane
    when :kick then kick
    when :hat, :open_hat then drum.hat(ev.vel, open: lane == :open_hat)
    when :snare then drum.snare(ev.vel)
    else concrete_tone(ev)
    end
  end

  def render_concrete_event!(mixer, ev, lane, bus, samples, kick, bpm)
    offset = (ev.time * SAMPLE_RATE).round
    mixer.bus(bus).add_mono!(offset, samples, lane == :hat ? 0.76 : 1.0, lane == :hat ? 1.0 : 1.0)
    # Rumble is derived from the kick tail rather than another oscillator.
    if lane == :kick
      tail = kick.drop((0.08 * SAMPLE_RATE).round)
      mixer.bus(:sub).add_mono!(offset + (60.0 / bpm * 0.32 * SAMPLE_RATE).round, tail, 0.7, 0.7)
    elsif lane == :melody
      delay = (45.0 / bpm * SAMPLE_RATE).round
      mixer.bus(:melody).add_mono!(offset + delay, samples, 0.15, 0.30)
      mixer.bus(:melody).add_mono!(offset + delay * 2, samples, 0.13, 0.07)
    end
  end

  def concrete_master_chain!(mixer, events)
    # A sixteenth at this tempo, not a fixed 140 ms: the duck breathes with
    # the groove instead of against it.
    release_ms = (60.0 / mixer.bpm / 4.0 * 1000.0).round.clamp(90, 260)
    duck = mixer.sidechain_curve!(events, 0.62, release_ms)
    %i[sub bass].each { |bus| mixer.duck!(bus, duck) }
    mix = mixer.mixdown
    Master.dc_block!(mix)
    Master.width!(mix, 1.08, mono_below: 110.0)
    Master.normalize!(mix)
    Master.limit!(mix, ceiling: 0.94)
    Master.fades!(mix)
    mix
  end

  def concrete_outputs(opts, mix, mixer, duration, bpm, bars, rng)
    base = File.expand_path(opts.out || File.join(ENGINE_ROOT, "concrete")).sub(/\.(wav|mp3)\z/, "")
    refuse_existing_outputs!(["#{base}.wav", "#{base}.quality.json"], overwrite: opts.overwrite)
    FileUtils.mkdir_p(File.dirname(base))
    Wav.write_16bit("#{base}.wav", mix)
    shares = %i[drums sub bass melody chords].to_h { |bus| [bus.to_s, mixer.rms(bus)] }
    write_quality(base, mix, Master.lufs_estimate(mix), shares, duration, { sonitex: nil, swing: 50.0 })
    puts "dilla concrete: #{bpm} BPM, #{bars} bars, seed #{rng.seed} -> #{base}.wav"
  end

  def render_industrial_techno(opts)
    opts.bpm = (opts.bpm || 132).to_f.clamp(60.0, 240.0)
    opts.bars = (opts.bars || 16).to_i.clamp(1, 128)
    seed = opts.seed
    rng = Rng.new(seed)
    performer = catalogue.fetch("performers").first
    profile = { "spread_ms" => 2.0, "nudge" => { "kick" => 0.0, "snare" => 0.0, "hat" => 0.0, "ghost" => 0.0 }, "drag_ms" => 0.0, "anticipation" => 0.0 }
    groove = Groove.new(bpm: opts.bpm, swing: 50.0, profile: profile, performer: performer)
    kit = catalogue.fetch("kits").fetch("kit_break")
    rig = catalogue.fetch("rigs").fetch("basement")
    duration = opts.bars.to_i * groove.bar_s + 2.5
    mixer = Mixer.new(duration, rig, rng)
    drum_kit = DrumKit.new(kit, rng: Random.new(rng.seed ^ 0xD11A))
    n_bars = opts.bars
    progress = techno_progressions.find { |p| p["id"] == opts.piece } || techno_progressions.first
    events = techno_events(groove, n_bars, progress)
    render_techno_events!(mixer, events, drum_kit, kit)
    mix = techno_master_chain!(mixer, rng)
    out_base = opts.out ? File.expand_path(opts.out) : File.join(ENGINE_ROOT, "industrial-techno")
    out_base = out_base.sub(/\.(wav|mp3)\z/, "")
    write_techno_outputs(opts, out_base, mix, mixer, duration, n_bars, rng)
  end

  # Both engines read the same periodic score, including phase and dynamics.
  def industrial_events(groove, bars, profile)
    (bars * 16).times.flat_map do |tick|
      industrial_voices.flat_map do |lane, spec|
        spec.fetch("cycles").filter_map do |cycle|
          position = (tick + profile.fetch("phase") * cycle.fetch("phase", 0)) % cycle.fetch("period")
          hit = cycle.fetch("hits").find { |step, _| step == position }
          next unless hit

          velocity = tick % 4 == 0 ? spec.fetch("downbeat", hit.last) : hit.last
          Event.new(tick * groove.sixteenth_s, spec.fetch("sound").first, lane, nil, velocity * profile.fetch("weight"), nil)
        end
      end
    end
  end

  def industrial_voice(event)
    length, attack, level, = industrial_voices.fetch(event.lane).fetch("sound")
    phase = low = band = previous = 0.0
    Array.new((length * SAMPLE_RATE).round) do |i|
      t = i.to_f / SAMPLE_RATE
      a = 2 * Math::PI * t
      noise = NOISE[i % NOISE.length]
      low += (noise - low) * 0.14
      high = noise - previous
      previous = noise
      value = case event.lane
              when :ghost_kick, :low_tom
                hz = (event.lane == :ghost_kick ? 47 : 73) + 85 * Math.exp(-t / 0.019)
                phase += 2 * Math::PI * hz / SAMPLE_RATE
                Math.tanh(1.9 * Math.sin(phase)) * 0.78 + 0.09 * Math.sin(phase * 2.37)
              when :steel_rim
                0.55 * Math.sin(a * 811) + 0.24 * Math.sin(a * 1397) + 0.13 * high
              when :relay_hit
                Math.tanh(2.8 * (0.55 * Math.sin(a * 263 + 2 * Math.sin(a * 691)) + 0.27 * Math.sin(a * 1791) + 0.18 * high))
              when :noise_blast
                band += (noise - band) * [0.65, 1 - Math.exp(-2 * Math::PI * 1700 / SAMPLE_RATE)].min
                Math.tanh(2.2 * (0.7 * (band - low) + 0.24 * Math.sin(a * 1193) * Math.exp(-t / 0.13))) * (0.76 + 0.24 * Math.cos(a * 19))
              end
      envelope = [1.0, t / attack].min * Math.exp(-t / (length * 0.24)) * ((length - t) / 0.006).clamp(0.0, 1.0)
      value * envelope * event.vel * level
    end
  end

  def techno_events(groove, n_bars, progress = nil)
    progress ||= techno_progressions.first
    events = []
    n_bars.times do |bar|
      (progress.fetch("drum_grid", {}).each do |lane, hits|
        hits.each do |step, vel|
          events << Event.new((bar * 16 + step) * groove.sixteenth_s, 0.0, lane.to_sym, nil, vel, nil)
        end
      end)
      events << Event.new(bar * groove.bar_s, 0.5, :bass, 33 + (bar.even? ? 3 : 10), 0.8, nil)
    end
    industrial = progress["industrial"]
    events.concat(Dilla.industrial_events(groove, n_bars, industrial)) if industrial && industrial.fetch("weight", 1).positive?
    events.sort_by!(&:time)
    events
  end

  def render_techno_events!(mixer, events, drum_kit, kit)
    bass, drums = events.partition { |event| event.lane == :bass }
    render_drum_events!(mixer, { drum: drums }, drum_kit, kit)
    instrument = Instruments.new(kit, voices.fetch("tape_strings"), theory)
    bass.each do |event|
      samples = instrument.bass(event.midi, event.vel, event.dur)
      mixer.bus(:bass).add_mono!((event.time * SAMPLE_RATE).round, samples, 0.95, 0.95)
    end
  end

  def techno_master_chain!(mixer, rng)
    mixer.render_vinyl(0.03)
    mix = mixer.mixdown
    Master.dc_block!(mix)
    Master.tilt!(mix, -0.8)
    Master.warmth!(mix, 0.12)
    Master.saturate!(mix, 1.12, knee: 0.70)
    Sonitex.apply!(mix, "subtle", 1, rng)
    Master.width!(mix, 1.08, mono_below: 110.0)
    Master.normalize!(mix)
    Master.limit!(mix, ceiling: 0.94)
    Master.fades!(mix)
    mix
  end

  def write_techno_outputs(opts, out_base, mix, mixer, duration, n_bars, rng)
    refuse_existing_outputs!(["#{out_base}.wav", "#{out_base}.quality.json"], overwrite: opts.overwrite)
    FileUtils.mkdir_p(File.dirname(out_base))
    wav_path = "#{out_base}.wav"
    Wav.write_16bit(wav_path, mix)
    lufs = Master.lufs_estimate(mix)
    write_quality(out_base, mix, lufs, { "drums" => mixer.rms(:drums), "sub" => mixer.rms(:sub), "bass" => mixer.rms(:bass) }, duration, { sonitex: "subtle", swing: 50.0 })
    puts format("dilla industrial-techno: %.1f BPM, %d bars, seed %s -> %s (%.1f LUFS)", opts.bpm.to_f, n_bars, rng.seed, wav_path, lufs)
  end
end

# entry point

if $PROGRAM_NAME == __FILE__
  status = begin
    Dilla.run(ARGV)
  rescue Dilla::UsageError => e
    warn "dilla: #{e.message}"
    2
  rescue Errno::EEXIST => e
    warn "dilla: #{e.message}"
    1
  end
  exit(status.is_a?(Integer) ? status : 0)
end
