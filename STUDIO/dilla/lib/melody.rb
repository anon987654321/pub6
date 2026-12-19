# frozen_string_literal: true

# Motif grammar for club/techno melodies. The generator works from an
# authored keys grid (MIDI numbers per step) and a profile of cells, so the
# harmonic content stays in the sample/loop while rhythm, density, octave
# variation, and answers are controlled by the profile.
module Dilla
  module Melody
    Cell = Struct.new(:steps, :durations, :velocities, keyword_init: true)
    Profile = Struct.new(
      :cells, :gate, :density, :variation,
      :answer_step, :answer_velocity, :answer_duration,
      keyword_init: true
    )

    module_function

    def parse(raw)
      raw ||= {}
      cells = Array(raw["cells"]).map do |cell|
        Cell.new(
          steps: Array(cell["steps"]).map(&:to_i),
          durations: Array(cell["durations"]).map(&:to_f),
          velocities: Array(cell["velocities"]).map(&:to_f)
        )
      end
      Profile.new(
        cells: cells,
        gate: raw.fetch("gate", 0.85).to_f,
        density: raw.fetch("density", 0.7).to_f.clamp(0.0, 1.0),
        variation: raw.fetch("variation", 0.2).to_f.clamp(0.0, 1.0),
        answer_step: raw["answer_step"] ? raw["answer_step"].to_i : nil,
        answer_velocity: raw.fetch("answer_velocity", 0.4).to_f,
        answer_duration: raw.fetch("answer_duration", 2).to_f
      )
    end

    def generate(profile:, keys_midi:, cycles:, step_s:, rng:, start_tick: 0)
      return [] if profile.cells.empty? || keys_midi.empty? || cycles <= 0

      events = []
      cycles.times do |cycle|
        cell = profile.cells[rng.rand(profile.cells.length)]
        base = cycle * keys_midi.length
        cell_events(events, profile, keys_midi, cell, base, step_s, rng, start_tick)
        answer_event(events, profile, keys_midi, base, step_s, rng, start_tick)
      end
      events
    end

    def cell_events(events, profile, keys_midi, cell, base, step_s, rng, start_tick)
      cell.steps.each_with_index do |step, index|
        next if rng.rand > profile.density

        notes = notes_at(keys_midi, base + step)
        next unless notes

        events << {
          start: (start_tick + base + step) * step_s,
          dur: cell.durations[index].to_f * step_s * profile.gate,
          midi: transpose(notes.last, profile, rng).clamp(24, 96),
          vel: (cell.velocities[index] * (1.0 + jitter(profile.variation, rng))).clamp(0.05, 1.0),
          meta: { cell: index, step: step, answer: false }
        }
      end
    end

    def answer_event(events, profile, keys_midi, base, step_s, rng, start_tick)
      return unless profile.answer_step

      notes = notes_at(keys_midi, base + profile.answer_step)
      return unless notes

      events << {
        start: (start_tick + base + profile.answer_step) * step_s,
        dur: profile.answer_duration * step_s * profile.gate,
        midi: transpose(notes.last, profile, rng).clamp(24, 96),
        vel: profile.answer_velocity,
        meta: { cell: -1, step: profile.answer_step, answer: true }
      }
    end

    def notes_at(keys_midi, tick)
      index = tick % keys_midi.length
      direct = keys_midi[index]
      return direct if direct

      1.upto(keys_midi.length - 1) do |offset|
        [-offset, offset].each do |delta|
          candidate = keys_midi[(index + delta) % keys_midi.length]
          return candidate if candidate
        end
      end
      nil
    end

    def transpose(midi, profile, rng)
      midi + (rng.rand < profile.variation ? (rng.rand < 0.5 ? -12 : 12) : 0)
    end

    def jitter(amount, rng)
      (rng.rand * 2.0 - 1.0) * amount
    end
  end
end