# frozen_string_literal: true

require "json"
require "stringio"
require "zlib"
require "rexml/document"
require "rexml/xpath"
require "pathname"
require "fileutils"
require_relative "../../repligen/subprocess"

module Studio
  module ALS
    SCHEMA = "studio.ableton-live-set.v1"

    class ParseError < StandardError; end

    # Ableton Live Set files are normally gzip-compressed XML. The parser also
    # accepts plain XML so extracted/diagnostic files can be inspected.
    class Parser
      MAX_SOURCE_BYTES = 256 * 1024 * 1024
      TRACK_TYPES = %w[MidiTrack AudioTrack GroupTrack ReturnTrack MasterTrack].freeze
      CLIP_TYPES = %w[MidiClip AudioClip].freeze
      NOTE_TYPES = %w[MidiNoteEvent].freeze
      AUTOMATION_POINT_TYPES = %w[FloatEvent EnumEvent BoolEvent MidiCCEvent].freeze

      def parse(source)
        bytes, source_name = read_source(source)
        xml = inflate(bytes)
        raise ParseError, "Live Set XML exceeds #{MAX_SOURCE_BYTES} bytes" if xml.bytesize > MAX_SOURCE_BYTES
        if xml.match?(/<!\s*(?:DOCTYPE|ENTITY)/i)
          raise ParseError, "DTD and entity declarations are not accepted in Live Set XML"
        end

        root = xml_root(xml)
        live_set = locate_live_set(root)
        raise ParseError, "no LiveSet element found" unless live_set

        tracks = parse_tracks(live_set)
        project_document(root, live_set, source_name, tracks)
      rescue REXML::ParseException => error
        raise ParseError, "invalid Live Set XML: #{error.message}"
      rescue Zlib::Error => error
        raise ParseError, "could not decompress Live Set: #{error.message}"
      end

      private

      def xml_root(xml)
        document = REXML::Document.new(xml)
        root = document.root
        raise ParseError, "XML document has no root element" unless root

        root
      end

      def locate_live_set(root)
        root.name == "LiveSet" ? root : descendants(root, "LiveSet").first
      end

      def parse_tracks(live_set)
        tracks_node = descendants(live_set, "Tracks").first
        track_elements(tracks_node).each_with_index.map do |element, index|
          parse_track(element, index)
        end
      end

      def project_document(root, live_set, source_name, tracks)
        {
          "schema" => SCHEMA,
          "source_file" => source_name,
          "title" => project_title(live_set, source_name),
          "ableton_version" => ableton_version(root),
          "tempo_bpm" => project_tempo(live_set),
          "time_signature" => time_signature(live_set),
          "tracks" => tracks,
          "limitations" => limitations_document
        }
      end

      def limitations_document
        {
          "audio_content" => "Audio clips are represented by file references; sample bytes are not embedded in this archive.",
          "device_state" => "Native Ableton device parameters and third-party plug-in state are not interpreted or re-instantiated by this parser.",
          "warp_processing" => "Warp-marker coordinates and warp-enabled flags are exported; the actual warped audio rendering still requires an audio engine or DAW.",
          "automation" => "Supported automation event points are exported; complex device-specific automation semantics may require Live.",
        }
      end

      def read_source(source)
        if source.respond_to?(:read)
          [source.read.to_s.b, source.respond_to?(:path) ? File.basename(source.path.to_s) : "(stream)"]
        else
          path = File.expand_path(source.to_s)
          raise ParseError, "Live Set file does not exist: #{path}" unless File.file?(path)

          size = File.size(path)
          raise ParseError, "Live Set file exceeds #{MAX_SOURCE_BYTES} bytes" if size > MAX_SOURCE_BYTES
          [File.binread(path), File.basename(path)]
        end
      rescue SystemCallError => error
        raise ParseError, "could not read Live Set: #{error.message}"
      end

      def inflate(bytes)
        return bytes unless bytes.start_with?("\x1f\x8b".b)

        reader = Zlib::GzipReader.new(StringIO.new(bytes))
        output = String.new(encoding: Encoding::BINARY)
        while (chunk = reader.read(64 * 1024)) && !chunk.empty?
          output << chunk
          raise ParseError, "decompressed Live Set exceeds #{MAX_SOURCE_BYTES} bytes" if output.bytesize > MAX_SOURCE_BYTES
        end
        output
      ensure
        reader&.close
      end

      def track_elements(tracks_node)
        return [] unless tracks_node

        tracks_node.elements.to_a.select { |element| TRACK_TYPES.include?(element.name) }
      end

      def parse_track(element, index)
        clips = descendants(element).select { |child| CLIP_TYPES.include?(child.name) }
        {
          "id" => element.attributes["Id"],
          "kind" => element.name.sub(/Track\z/, "").downcase,
          "name" => track_name(element, index),
          "clips" => clips.map { |clip| parse_clip(clip) },
          "automation" => automation(element)
        }
      end

      def track_name(track, index)
        name = preferred_name(descendants(track, "Name").first)
        name ||= track.attributes["Name"]
        name.to_s.empty? ? "#{track.name.downcase}-#{index + 1}" : name.to_s
      end

      def parse_clip(clip)
        timing = clip_timing(clip)
        name = preferred_name(descendants(clip, "Name").first)

        result = {
          "kind" => clip.name.sub(/Clip\z/, "").downcase,
          "id" => clip.attributes["Id"],
          "name" => name.to_s.empty? ? clip.name : name,
          "start_beats" => timing.fetch(:start_beats),
          "length_beats" => timing.fetch(:length_beats),
          "content_start_beats" => timing.fetch(:content_start),
          "content_end_beats" => timing.fetch(:content_end),
          "loop_start_beats" => timing.fetch(:loop_start),
          "loop_end_beats" => timing.fetch(:loop_end),
          "loop_enabled" => boolean_value(value_for(clip, "LoopOn")),
          "notes" => clip.name == "MidiClip" ? midi_notes(clip) : [],
          "audio_references" => clip.name == "AudioClip" ? audio_references(clip) : [],
          "is_warped" => clip.name == "AudioClip" ? boolean_value(value_for(clip, "IsWarped")) : nil,
          "warp_markers" => clip.name == "AudioClip" ? warp_markers(clip) : [],
          "automation" => automation(clip)
        }
        result["loop_enabled"] = false if result["loop_enabled"].nil?
        result
      end

      def clip_timing(clip)
        loop_start = value_for(clip, "LoopStart")
        loop_end = value_for(clip, "LoopEnd")
        content_start = value_for(clip, "CurrentStart")
        content_end = value_for(clip, "CurrentEnd")
        start_beats = clip_position(clip)
        length_beats = numeric_attribute(clip, "Duration", "Length")
        end_value = numeric_value(content_end)
        start_value = numeric_value(content_start)
        length_beats ||= end_value - start_value if end_value && start_value
        length_beats ||= numeric_value(loop_end) - numeric_value(loop_start) if loop_end && loop_start
        {
          loop_start: numeric_value(loop_start), loop_end: numeric_value(loop_end),
          content_start: numeric_value(content_start), content_end: numeric_value(content_end),
          start_beats: start_beats, length_beats: length_beats
        }
      end

      def clip_position(clip)
        value = numeric_attribute(clip, "Time", "Position", "Start")
        return value unless value.nil?

        parent = clip.parent
        while parent && parent.respond_to?(:attributes)
          value = numeric_attribute(parent, "Time", "Position", "Start")
          return value unless value.nil?
          parent = parent.parent
        end
        0.0
      end

      def midi_notes(clip)
        descendants(clip).select { |node| NOTE_TYPES.include?(node.name) }.map do |node|
          key_track = ancestor(node, "KeyTrack")
          key_node = key_track && descendants(key_track, "MidiKey").first
          pitch = numeric_attribute(node, "Pitch", "Key")
          pitch ||= numeric_value(node_value(key_node)) if key_node
          raw_velocity = numeric_attribute(node, "Velocity")
          {
            "id" => node.attributes["NoteId"] || node.attributes["Id"],
            "pitch" => pitch&.to_i,
            "start_beats" => numeric_attribute(node, "Time", "Start") || 0.0,
            "duration_beats" => numeric_attribute(node, "Duration", "Length") || 0.0,
            "velocity" => raw_velocity ? (raw_velocity / 127.0).clamp(0.0, 1.0) : 0.0,
            "velocity_raw" => raw_velocity,
            "release_velocity" => numeric_attribute(node, "OffVelocity", "ReleaseVelocity"),
            "enabled" => boolean_value(node.attributes["IsEnabled"] || node.attributes["Enabled"]),
            "probability" => numeric_attribute(node, "Probability"),
            "velocity_deviation" => numeric_attribute(node, "VelocityDeviation")
          }
        end
      end

      def audio_references(clip)
        references = descendants(clip).select { |node| %w[FileRef OriginalFileRef].include?(node.name) }
        references = descendants(clip, "SampleRef") if references.empty?
        references.map do |node|
          {
            "kind" => node.name,
            "name" => value_for(node, "Name") || node.attributes["Name"],
            "path" => value_for(node, "Path") || node.attributes["Path"],
            "relative_path" => value_for(node, "RelativePath") || value_for(node, "RelativePathName"),
            "type" => node.attributes["Type"],
            "id" => node.attributes["Id"]
          }.reject { |_key, value| value.nil? || value == "" }
        end.uniq
      end

      def warp_markers(clip)
        descendants(clip, "WarpMarker").map do |marker|
          {
            "seconds" => numeric_attribute(marker, "SecTime", "Seconds"),
            "beats" => numeric_attribute(marker, "BeatTime", "Beats")
          }.reject { |_key, value| value.nil? }
        end
      end

      def automation(node)
        descendants(node, "AutomationEnvelope").map do |envelope|
          target = descendants(envelope, "AutomationTarget").first
          points = descendants(envelope).select { |child| AUTOMATION_POINT_TYPES.include?(child.name) }.map do |point|
            {
              "kind" => point.name,
              "time_beats" => numeric_attribute(point, "Time") || 0.0,
              "value" => numeric_attribute(point, "Value"),
              "curve_control1" => numeric_attribute(point, "CurveControl1"),
              "curve_control2" => numeric_attribute(point, "CurveControl2")
            }.reject { |_key, value| value.nil? }
          end
          {
            "target_id" => target && (target.attributes["Id"] || value_for(target, "Id")),
            "points" => points
          }
        end
      end

      def project_title(live_set, source_name)
        value = live_set.attributes["Name"] || preferred_name(live_set.elements["Name"])
        value.to_s.empty? ? File.basename(source_name.to_s, File.extname(source_name.to_s)) : value
      end

      def preferred_name(name_node)
        return nil unless name_node

        %w[UserName EffectiveName].each do |field|
          value = node_value(descendants(name_node, field).first)
          return value unless value.to_s.empty?
        end
        value = node_value(name_node)
        value unless value.to_s.empty?
      end

      def ableton_version(root)
        %w[MajorVersion MinorVersion Creator SchemaChangeCount].each_with_object({}) do |key, result|
          value = root.attributes[key]
          result[key.downcase] = value if value
        end
      end

      def master_track(live_set)
        descendants(live_set, "MasterTrack").first
      end

      def project_tempo(live_set)
        master = master_track(live_set)
        tempo = master && descendants(master, "Tempo").first
        tempo ||= descendants(live_set, "Tempo").first
        return nil unless tempo

        manual = descendants(tempo, "Manual").first
        value = manual ? node_value(manual) : node_value(tempo)
        numeric_value(value)
      end

      def time_signature(live_set)
        master = master_track(live_set)
        node = master && descendants(master, "TimeSignature").first
        node ||= descendants(live_set, "TimeSignature").first
        return nil unless node

        numerator = numeric_value(value_for(node, "Numerator"))
        denominator = numeric_value(value_for(node, "Denominator"))
        return nil unless numerator && denominator

        { "numerator" => numerator.to_i, "denominator" => denominator.to_i }
      end

      def value_for(node, name)
        child = descendants(node, name).first
        child && node_value(child)
      end

      def numeric_attribute(node, *names)
        names.each do |name|
          value = node.attributes[name]
          parsed = numeric_value(value)
          return parsed unless parsed.nil?
        end
        nil
      end

      def numeric_value(value)
        return nil if value.nil?

        Float(value)
      rescue ArgumentError, TypeError
        nil
      end

      def boolean_value(value)
        return nil if value.nil?

        %w[true 1 yes].include?(value.to_s.downcase)
      end

      def node_value(node)
        return nil unless node

        node.attributes["Value"] || node.attributes["value"] || node.text
      end

      def ancestor(node, name)
        current = node.parent
        while current
          return current if current.respond_to?(:name) && current.name == name
          current = current.parent
        end
        nil
      end

      def descendants(node, name = nil, result = [])
        return result unless node.respond_to?(:elements)

        node.elements.each do |child|
          result << child if name.nil? || child.name == name
          descendants(child, name, result)
        end
        result
      end
    end

    # Export writes parsed ALS projects to JSON and self-contained Ruby DSL archives.
    module Export
      module_function

      def to_json(project)
        JSON.pretty_generate(project) + "\n"
      end

      def write_json(project, path)
        write_atomic(path, to_json(project))
      end

      def to_ruby(project)
        lines = builder_container_lines + builder_clip_lines
        lines << "PROJECT = AbletonArchiveBuilder.new.project(#{literal(project.reject { |key, _| key == "tracks" })}) do"

        Array(project["tracks"]).each do |track|
          track_attributes = track.reject { |key, _| key == "clips" }
          lines << "  track(#{literal(track_attributes)}) do"
          Array(track["clips"]).each do |clip|
            clip_attributes = clip.reject { |key, _| %w[notes audio_references automation].include?(key) }
            lines << "    clip(#{literal(clip_attributes)}) do"
            Array(clip["notes"]).each { |note| lines << "      note(#{literal(note)})" }
            Array(clip["audio_references"]).each { |reference| lines << "      audio_reference(#{literal(reference)})" }
            Array(clip["automation"]).each { |envelope| lines << "      automation(#{literal(envelope)})" }
            lines << "    end"
          end
          Array(track["automation"]).each { |envelope| lines << "    automation(#{literal(envelope)})" }
          lines << "  end"
        end
        lines << "end"
        lines.join("\n") + "\n"
      end

      def builder_container_lines
        [
          "# frozen_string_literal: true",
          "# Ableton Live Set composition archive; generated by Studio::ALS.",
          "# Audio files and native device state remain external references.",
          "",
          "class AbletonArchiveBuilder",
          "  def project(attributes, &block)",
          '    @project = attributes.merge("tracks" => [], "automation" => [])',
          "    instance_exec(&block) if block",
          "    @project",
          "  end",
          "",
          "  def track(attributes, &block)",
          '    item = attributes.merge("clips" => [], "automation" => [])',
          '    @project.fetch("tracks") << item',
          "    previous = @track",
          "    @track = item",
          "    instance_exec(&block) if block",
          "    @track = previous",
          "    item",
          "  end",
          ""
        ]
      end

      def builder_clip_lines
        [
          "  def clip(attributes, &block)",
          '    item = attributes.merge("notes" => [], "audio_references" => [], "automation" => [])',
          '    @track.fetch("clips") << item',
          "    previous = @clip",
          "    @clip = item",
          "    instance_exec(&block) if block",
          "    @clip = previous",
          "    item",
          "  end",
          "",
          '  def note(attributes) = @clip.fetch("notes") << attributes',
          "  def automation(attributes)",
          '    target = @clip || @track || @project',
          '    (target["automation"] ||= []) << attributes',
          "  end",
          '  def audio_reference(attributes) = @clip.fetch("audio_references") << attributes',
          "end",
          ""
        ]
      end

      def write_ruby(project, path)
        write_atomic(path, to_ruby(project))
      end

      def write_both(project, json_path:, ruby_path:)
        write_json(project, json_path)
        write_ruby(project, ruby_path)
        { json: File.expand_path(json_path), ruby: File.expand_path(ruby_path) }
      end

      def write_atomic(path, content)
        destination = File.expand_path(path)
        FileUtils.mkdir_p(File.dirname(destination))
        temporary = "#{destination}.tmp-#{Process.pid}"
        File.binwrite(temporary, content)
        File.rename(temporary, destination)
        destination
      ensure
        File.delete(temporary) if temporary && File.exist?(temporary)
      end

      def literal(value)
        case value
        when Hash
          "{ " + value.map { |key, item| "#{key.to_s.dump} => #{literal(item)}" }.join(", ") + " }"
        when Array
          "[ " + value.map { |item| literal(item) }.join(", ") + " ]"
        when String
          value.dump
        when Numeric, TrueClass, FalseClass, NilClass
          value.inspect
        else
          value.to_s.dump
        end
      end
    end

    # Inventory scans a directory of .als files and produces an index.
    class Inventory
      def initialize(parser: Parser.new)
        @parser = parser
      end

      def scan(directory, export_all: false)
        root = File.expand_path(directory)
        raise ParseError, "inventory directory does not exist: #{root}" unless File.directory?(root)

        paths = Dir.glob(File.join(root, "**", "*.als")).select { |path| File.file?(path) }.sort
        sets = []
        failures = []
        paths.each do |path|
          relative = path.delete_prefix("#{root}/")
          begin
            sets << scan_entry(path, relative, export_all)
          rescue ParseError, SystemCallError => error
            failures << { "path" => relative, "error" => "#{error.class}: #{error.message}" }
          end
        end
        inventory_document(root, sets, failures)
      end

      def scan_entry(path, relative, export_all)
        project = @parser.parse(path)
        if export_all
          base = path.sub(/\.als\z/i, "")
          Export.write_both(project, json_path: "#{base}.json", ruby_path: "#{base}.rb")
        end
        set_summary(project, relative, path)
      end

      def set_summary(project, relative, path)
        tracks = Array(project["tracks"])
        clips = tracks.flat_map { |track| Array(track["clips"]) }
        {
          "path" => relative,
          "title" => project["title"],
          "tempo_bpm" => project["tempo_bpm"],
          "time_signature" => project["time_signature"],
          "track_count" => tracks.length,
          "midi_track_count" => tracks.count { |track| track["kind"] == "midi" },
          "audio_track_count" => tracks.count { |track| track["kind"] == "audio" },
          "clip_count" => clips.length,
          "midi_note_count" => clips.sum { |clip| Array(clip["notes"]).length },
          "audio_reference_count" => clips.sum { |clip| Array(clip["audio_references"]).length },
          "automation_envelope_count" => tracks.sum { |track| Array(track["automation"]).length } +
                                         clips.sum { |clip| Array(clip["automation"]).length },
          "file_size_bytes" => File.size(path)
        }
      end

      def inventory_document(root, sets, failures)
        {
          "schema" => "studio.ableton-inventory.v1",
          "root_name" => File.basename(root),
          "set_count" => sets.length,
          "failure_count" => failures.length,
          "sets" => sets,
          "failures" => failures
        }
      end
    end

    # Optional offline audio bridge. It invokes local binaries with argv arrays
    # (never a shell string) and keeps the neutral FluidSynth render untouched.
    class AudioRenderError < StandardError; end

    class AudioRenderer
      DEFAULT_SAMPLE_RATE = 44_100
      DEFAULT_TIMEOUT_SECONDS = 1_800
      DEFAULT_ANALOG_FILTERS = "asoftclip=type=tanh:threshold=0.92:output=0.96,vibrato=f=4.7:d=0.035,lowpass=f=15000"

      def initialize(fluidsynth: "fluidsynth", ffmpeg: "ffmpeg", sample_rate: DEFAULT_SAMPLE_RATE,
                     timeout: DEFAULT_TIMEOUT_SECONDS)
        @fluidsynth = fluidsynth
        @ffmpeg = ffmpeg
        @sample_rate = Integer(sample_rate)
        @timeout = Float(timeout)
        raise ArgumentError, "sample rate must be between 22050 and 192000" unless @sample_rate.between?(22_050, 192_000)
        raise ArgumentError, "render timeout must be finite and positive" unless @timeout.finite? && @timeout.positive?
      end

      def render(midi_path:, soundfont:, wav_path:, analog: false, analog_path: nil)
        raise AudioRenderError, "MIDI file does not exist: #{midi_path}" unless File.file?(midi_path)
        raise AudioRenderError, "SoundFont file does not exist: #{soundfont}" unless File.file?(soundfont)

        destination = File.expand_path(wav_path)
        FileUtils.mkdir_p(File.dirname(destination))
        neutral_temp = temporary_path(destination)
        command = [
          @fluidsynth, "-ni", "-r", @sample_rate.to_s, "-F", neutral_temp,
          "-T", "wav", soundfont, midi_path
        ]
        run!(command, "FluidSynth")
        raise AudioRenderError, "FluidSynth did not create #{neutral_temp}" unless File.file?(neutral_temp)
        File.rename(neutral_temp, destination)

        result = { wav: destination }
        result[:analog_wav] = render_analog(destination, analog_path) if analog
        result
      ensure
        File.delete(neutral_temp) if neutral_temp && File.file?(neutral_temp)
      end

      private

      def render_analog(destination, analog_path)
        processed = File.expand_path(analog_path || destination.sub(/\.wav\z/i, "") + "-analog.wav")
        FileUtils.mkdir_p(File.dirname(processed))
        analog_temp = temporary_path(processed)
        run!([@ffmpeg, "-hide_banner", "-loglevel", "error", "-y", "-i", destination,
              "-af", DEFAULT_ANALOG_FILTERS, analog_temp], "FFmpeg analog chain")
        raise AudioRenderError, "FFmpeg did not create #{analog_temp}" unless File.file?(analog_temp)
        File.rename(analog_temp, processed)
        processed
      ensure
        File.delete(analog_temp) if analog_temp && File.file?(analog_temp)
      end

      def temporary_path(destination)
        directory = File.dirname(destination)
        basename = File.basename(destination).sub(/\.wav\z/i, "")
        File.join(directory, ".#{basename}.#{Process.pid}.tmp.wav")
      end

      def run!(command, label)
        _stdout, stderr, status = Studio::Subprocess.capture3(*command, timeout: @timeout)
        return if status.success?

        raise AudioRenderError, "#{label} failed (#{status.exitstatus}): #{stderr.to_s.lines.last(8).join.strip}"
      rescue Studio::Subprocess::TimeoutError => error
        raise AudioRenderError, "#{label} timed out after #{@timeout.round(1)}s: #{error.message}"
      rescue Studio::Subprocess::OutputLimitError => error
        raise AudioRenderError, "#{label} exceeded its output limit: #{error.message}"
      rescue Errno::ENOENT => error
        raise AudioRenderError, "#{label} executable not found (#{command.first.inspect}): #{error.message}"
      end
    end

    class MidiExporter
      DEFAULT_PPQN = 960
      DRUM_TRACK = /drum|kit|beat/i

      def initialize(ppqn: DEFAULT_PPQN)
        @ppqn = Integer(ppqn)
        raise ArgumentError, "PPQN must be between 24 and 32767" unless @ppqn.between?(24, 32_767)
      end

      def write(project, path)
        midi_tracks = Array(project["tracks"]).select { |track| track["kind"] == "midi" }
        tempo = project["tempo_bpm"].to_f
        tempo = 120.0 unless tempo.positive?
        track_chunks = [tempo_track(tempo, project["time_signature"])]
        midi_tracks.each_with_index do |track, index|
          channel = DRUM_TRACK.match?(track["name"].to_s) ? 9 : melodic_channel(index)
          track_chunks << instrument_track(track, channel)
        end
        header = "MThd".b + [6, 1, track_chunks.length, @ppqn].pack("Nnnn")
        write_atomic(path, header + track_chunks.join)
      end

      private

      def melodic_channel(index)
        candidate = index % 15
        candidate >= 9 ? candidate + 1 : candidate
      end

      def instrument_track(track, channel)
        rows = []
        Array(track["clips"]).each do |clip|
          clip_start = clip["start_beats"].to_f
          clip_length = clip["length_beats"].to_f
          loop_start = clip["loop_start_beats"].to_f
          loop_end = clip["loop_end_beats"].to_f
          loop_length = loop_end - loop_start
          looping = clip["loop_enabled"] == true && loop_length.positive?
          Array(clip["notes"]).each do |note|
            next if note["enabled"] == false
            next if note["pitch"].nil?

            local_start = note["start_beats"].to_f
            duration = [note["duration_beats"].to_f, 1.0 / @ppqn].max
            positions = if looping && clip_length.positive?
                          repeated_positions(local_start, clip_length, loop_start, loop_end)
                        else
                          [local_start]
                        end
            positions.each do |position|
              start_beat = clip_start + position
              rows.concat(note_events(start_beat, duration, note, channel))
            end
          end
        end
        track_chunk(track["name"].to_s, rows)
      end

      def repeated_positions(note_start, clip_length, loop_start, loop_end)
        loop_length = loop_end - loop_start
        return [note_start] unless loop_length.positive?
        return [note_start] if note_start < loop_start || note_start >= loop_end

        positions = []
        position = note_start
        while position < clip_length
          positions << position
          position += loop_length
          raise ParseError, "clip loop expansion exceeds 100000 note instances" if positions.length > 100_000
        end
        positions
      end

      def note_events(start_beat, duration_beats, note, channel)
        start_tick = [(start_beat * @ppqn).round, 0].max
        end_tick = [( (start_beat + duration_beats) * @ppqn).round, start_tick + 1].max
        pitch = note["pitch"].to_i.clamp(0, 127)
        source_velocity = note.key?("velocity_raw") && !note["velocity_raw"].nil? ? note["velocity_raw"].to_f : note["velocity"].to_f * 127.0
        velocity = source_velocity.round.clamp(1, 127)
        release_velocity = note["release_velocity"] ? note["release_velocity"].to_f.round.clamp(0, 127) : 0
        [
          [start_tick, 1, [0x90 | channel, pitch, velocity].pack("C*")],
          [end_tick, 0, [0x80 | channel, pitch, release_velocity].pack("C*")]
        ]
      end

      def tempo_track(bpm, time_signature)
        microseconds = (60_000_000.0 / bpm).round
        tempo = [0xff, 0x51, 0x03, (microseconds >> 16) & 0xff,
                 (microseconds >> 8) & 0xff, microseconds & 0xff].pack("C*")
        numerator = (time_signature && time_signature["numerator"] || 4).to_i.clamp(1, 32)
        denominator = (time_signature && time_signature["denominator"] || 4).to_i.clamp(1, 32)
        denominator_power = Math.log2(denominator).round.clamp(0, 7)
        signature = [0xff, 0x58, 0x04, numerator, denominator_power, 24, 8].pack("C*")
        track_chunk("Tempo", [[0, -1, tempo], [0, -1, signature]])
      end

      def track_chunk(name, rows)
        events = [[0, -2, meta_text(name)]]
        events.concat(rows)
        events.sort_by! { |tick, priority, _bytes| [tick, priority] }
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

      def meta_text(name)
        text = name.to_s.b
        [0xff, 0x03, text.bytesize].pack("C*") + text
      end

      def variable_length(value)
        buffer = value.to_i & 0x7f
        remaining = value.to_i >> 7
        while remaining.positive?
          buffer = (buffer << 8) | ((remaining & 0x7f) | 0x80)
          remaining >>= 7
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

      def write_atomic(path, bytes)
        destination = File.expand_path(path)
        FileUtils.mkdir_p(File.dirname(destination))
        temporary = "#{destination}.tmp-#{Process.pid}"
        File.binwrite(temporary, bytes)
        File.rename(temporary, destination)
        destination
      ensure
        File.delete(temporary) if temporary && File.exist?(temporary)
      end
    end
  end
end

if $PROGRAM_NAME == __FILE__
  require "optparse"
  command = ARGV.shift
  abort "usage: ruby als.rb export SET.als|DIRECTORY [--json PATH] [--ruby PATH] [--inventory PATH] [--export-all]\n       ruby als.rb inventory DIRECTORY [--inventory PATH] [--export-all]\n       ruby als.rb midi SET.als [--out PATH] [--ppqn 960] [--wav PATH --soundfont FILE.sf2] [--analog]" unless command

  case command
  when "export", "inventory"
    input = ARGV.shift
    abort "usage: ruby als.rb #{command} SET.als|DIRECTORY [--json PATH] [--ruby PATH] [--inventory PATH] [--export-all]" unless input

    base = File.join(File.dirname(File.expand_path(input)), File.basename(input, File.extname(input)))
    json_path = "#{base}.json"
    ruby_path = "#{base}.rb"
    inventory_path = nil
    export_all = false
    OptionParser.new do |parser|
      parser.on("--json PATH", "JSON composition archive path") { |value| json_path = value }
      parser.on("--ruby PATH", "Standalone Ruby DSL archive path") { |value| ruby_path = value }
      parser.on("--inventory PATH", "Batch inventory output (directory input)") { |value| inventory_path = value }
      parser.on("--export-all", "Write JSON and Ruby archives beside every valid .als in a directory") { export_all = true }
    end.parse!(ARGV)

    if File.directory?(input)
      inventory = Studio::ALS::Inventory.new.scan(input, export_all:)
      destination = inventory_path || File.join(File.expand_path(input), "Ableton-Inventory.json")
      Studio::ALS::Export.write_json(inventory, destination)
      puts "als-inventory: #{inventory.fetch("set_count")} sets indexed, #{inventory.fetch("failure_count")} failures, #{File.expand_path(destination)}"
      inventory.fetch("failures").each { |failure| warn "als-inventory: #{failure.fetch("path")}: #{failure.fetch("error")}" }
    elsif command == "export"
      project = Studio::ALS::Parser.new.parse(input)
      outputs = Studio::ALS::Export.write_both(project, json_path:, ruby_path:)
      puts "als-export: #{project.fetch("tracks").length} tracks, #{outputs.fetch(:json)}, #{outputs.fetch(:ruby)}"
    else
      abort "als: #{command} requires a directory input"
    end

  when "midi"
    input = ARGV.shift
    abort "usage: ruby als.rb midi SET.als [--out PATH] [--ppqn 960] [--wav PATH --soundfont FILE.sf2] [--analog]" unless input

    base = File.join(File.dirname(File.expand_path(input)), File.basename(input, File.extname(input)))
    output = "#{base}.mid"
    wav_path = nil
    soundfont = nil
    analog = false
    analog_path = nil
    ppqn = Studio::ALS::MidiExporter::DEFAULT_PPQN
    fluidsynth = "fluidsynth"
    ffmpeg = "ffmpeg"
    sample_rate = Studio::ALS::AudioRenderer::DEFAULT_SAMPLE_RATE
    render_timeout = Studio::ALS::AudioRenderer::DEFAULT_TIMEOUT_SECONDS
    OptionParser.new do |parser|
      parser.on("--out PATH", "MIDI output path") { |value| output = value }
      parser.on("--ppqn N", Integer, "ticks per quarter note (24..32767)") { |value| ppqn = value }
      parser.on("--wav PATH", "Render MIDI to WAV with FluidSynth") { |value| wav_path = value }
      parser.on("--soundfont PATH", "SoundFont required for --wav") { |value| soundfont = value }
      parser.on("--analog", "Apply optional FFmpeg soft-clip/vibrato/low-pass chain") { analog = true }
      parser.on("--analog-out PATH", "Processed WAV destination (defaults to *-analog.wav)") { |value| analog_path = value }
      parser.on("--fluidsynth BIN", "FluidSynth executable") { |value| fluidsynth = value }
      parser.on("--ffmpeg BIN", "FFmpeg executable") { |value| ffmpeg = value }
      parser.on("--sample-rate N", Integer, "FluidSynth output rate") { |value| sample_rate = value }
      parser.on("--render-timeout SECONDS", Float, "Maximum seconds per local renderer process (default 1800)") { |value| render_timeout = value }
    end.parse!(ARGV)

    project = Studio::ALS::Parser.new.parse(input)
    result = Studio::ALS::MidiExporter.new(ppqn:).write(project, output)
    count = Array(project["tracks"]).count { |track| track["kind"] == "midi" }
    puts "als-midi: #{count} MIDI tracks written to #{result}"
    if wav_path
      abort "als-midi: --soundfont is required with --wav" unless soundfont
      audio = Studio::ALS::AudioRenderer.new(fluidsynth:, ffmpeg:, sample_rate:, timeout: render_timeout).render(
        midi_path: result, soundfont:, wav_path:, analog:, analog_path:
      )
      puts "als-audio: #{audio.fetch(:wav)}"
      puts "als-audio: #{audio.fetch(:analog_wav)}" if audio[:analog_wav]
    elsif soundfont || analog || analog_path
      abort "als-midi: --soundfont/--analog options require --wav"
    end

  else
    abort "unknown command: #{command.inspect}"
  end
end
