# frozen_string_literal: true

require "json"
require "yaml"
require_relative "models"
require_relative "subprocess"

module Studio
  class ReplicateClient
    # Runs a chain of different Replicate models over one frame, each step
    # handing its output to the next. The chain is a laboratory, not a filter:
    # repair, then sharpen, then emulate stock, then grade locally.
    module Chain
      PATH = File.join(__dir__, "chains.yml").freeze
      IMAGE_INPUTS = %w[image input_image image_input start_image first_frame_image].freeze
      # Inputs worth keeping in a receipt: what the step decided, never an
      # uploaded URL, a token, or a provider's opaque payload.
      RECORDABLE = %w[prompt prompt_strength scale_factor creativity aspect_ratio seed
                      output_format output_quality guidance_scale num_inference_steps
                      safety_tolerance].freeze

      module_function

      def definitions = @definitions ||= YAML.safe_load_file(PATH) || {}

      # A chain is a list of steps. `steps: []` inside a mapping is the one
      # explicit way to declare a chain that develops nothing; a bare empty list
      # stays an error because it is far more likely to be a broken file.
      def definition(name)
        node = definitions.fetch(name.to_s) { raise ArgumentError, "unknown chain: #{name}" }
        if node.is_a?(Hash)
          steps = node.fetch("steps") { raise ArgumentError, "chain #{name} declares no steps key" }
          raise ArgumentError, "chain #{name} steps must be a list" unless steps.is_a?(Array)

          return steps
        end
        raise ArgumentError, "chain #{name} has no steps" if Array(node).empty?

        Array(node)
      end

      # Returns the developed frame's path and the provenance of every step.
      # A step that fails leaves the previous frame untouched and raises, so a
      # half-developed chain never passes for a finished one.
      def run(client:, frame:, definition:, subject:, directory:, budget: nil)
        steps = definition.is_a?(Array) ? definition : self.definition(definition)
        steps.each_with_index.reduce({ "path" => frame, "steps" => [], "intermediates" => [] }) do |carried, (step, index)|
          model = step.fetch("model")
          inputs = Models.any_inputs_for(model)
          key = IMAGE_INPUTS.find { |candidate| inputs.include?(candidate) }
          raise ArgumentError, "#{model} takes no image input" unless key

          budget&.consume!
          url = client.upload_file(carried.fetch("path"), subject:)
          # A cold start of a large Kontext fine-tune can exceed ten minutes;
          # a step may declare its own ceiling.
          output = client.predict(model, { key => url }.merge(step_inputs(step)),
                                  timeout: Integer(step.fetch("timeout", 600)))
          path = File.join(directory, next_name(carried.fetch("path"), index, model, output))
          client.download_url(first_url(output), path)
          File.chmod(0o600, path)
          carried.merge(
            "path" => path,
            "steps" => carried.fetch("steps") + [record(step, model, key)],
            "intermediates" => carried.fetch("intermediates") + [carried.fetch("path")]
          )
        end
      end

      def step_inputs(step)
        (step["inputs"] || {}).transform_keys(&:to_s)
      end

      def record(step, model, key)
        decided = step_inputs(step).select { |name, _| RECORDABLE.include?(name) }
        { "model" => model, "image_input" => key, "inputs" => decided }
      end

      def next_name(previous, index, model, output)
        stem = File.basename(previous.to_s, ".*")
        slug = model.split("/").last.gsub(/[^a-z0-9]+/i, "_")
        "#{stem}_#{index + 1}_#{slug}#{extension(output)}"
      end

      def extension(output)
        url = first_url(output).to_s
        found = File.extname(url.split("?").first.to_s).downcase
        %w[.jpg .jpeg .png .webp].include?(found) ? found : ".jpg"
      end

      # Replicate answers with a string, a list, or a hash per model family.
      def first_url(output)
        case output
        when String then output
        when Array then first_url(output.first)
        when Hash
          value = output["url"] || output["image"] || output["video"] || output.values.first
          first_url(value)
        else
          raise ArgumentError, "chain step returned no output: #{output.inspect[0, 120]}"
        end
      end


      # Typed graph execution
      #
      # `run` above assumes every step is image-in, image-out. A spectacle
      # chain needs depth maps, masks, video, audio and meshes, and some steps
      # branch. A graph step names its own id, the media type it produces, and
      # may reference an earlier step as "$id" (or "$source"). Local steps run
      # through ffmpeg, so the destructive half of a chain is free and
      # deterministic.


      GRAPH_MEDIA = {
        "image" => %w[.jpg .jpeg .png .webp].freeze,
        "video" => %w[.mp4 .mov .webm].freeze,
        "audio" => %w[.mp3 .wav .m4a].freeze,
        "mesh" => %w[.glb .gltf].freeze,
        "file" => %w[.mp4 .mov .webm .jpg .png].freeze
      }.freeze

      def graph_steps(definition)
        steps = definition.is_a?(Array) ? definition : self.definition(definition)
        seen = {}
        steps.each_with_index.map do |raw, index|
          step = raw.transform_keys(&:to_s)
          id = (step["id"] || "step#{index + 1}").to_s
          raise ArgumentError, "step id must not be empty" if id.empty?
          raise ArgumentError, "duplicate step id #{id}" if seen[id]
          raise ArgumentError, "step #{id} declares no model or local handler" unless step["model"] || step["local"]

          seen[id] = true
          {
            "id" => id,
            "model" => step["model"],
            "local" => step["local"],
            "inputs" => (step["inputs"] || {}).transform_keys(&:to_s),
            "produces" => (step["produces"] || "image").to_s,
            "timeout" => step["timeout"]
          }
        end
      end

      def selected_steps(definition, until_step)
        steps = graph_steps(definition)
        return steps if until_step.nil?

        index = steps.index { |step| step["id"] == until_step.to_s }
        raise ArgumentError, "unknown step #{until_step}" unless index

        steps[0..index]
      end

      # Validate the DAG and estimate what each step can cost, without spending.
      def plan(definition:, source: nil, reference: nil, until_step: nil)
        seen = {}
        selected_steps(definition, until_step).map do |step|
          refs = collect_refs(step["inputs"])
          refs.each do |ref|
            next if %w[source reference].include?(ref)
            raise ArgumentError, "step #{step["id"]} references $#{ref} before it is produced" unless seen[ref]
          end

          seen[step["id"]] = true
          {
            "id" => step["id"],
            "model" => step["model"],
            "local" => step["local"],
            "produces" => step["produces"],
            "references" => refs,
            "estimated_cost_usd" => estimate_step(step)
          }
        end
      end

      def run_graph(client:, source:, definition:, subject:, directory:, budget: nil, reference: nil,
                    until_step: nil, force: false)
        outputs = {}
        records = []
        steps = selected_steps(definition, until_step)
        require_priced_steps!(steps) if budget
        steps.each do |step|
          inputs = resolve_inputs(step["inputs"], outputs, source, reference)
          if step["local"]
            path = run_local(step, inputs, directory, force: force)
            outputs[step["id"]] = path
            records << { "id" => step["id"], "local" => step["local"], "output" => File.basename(path) }
            next
          end

          records << run_remote_step(client, step, inputs, subject, directory, outputs, budget)
        end
        { "path" => outputs.values.last, "steps" => records, "outputs" => outputs }
      end

      def run_remote_step(client, step, inputs, subject, directory, outputs, budget)
        model = step.fetch("model")
        uploaded = upload_inputs(client, inputs, subject)
        budget&.consume!(estimate_step(step))
        output = client.predict(model, uploaded, timeout: Integer(step["timeout"] || 600))
        path = File.join(directory, graph_name(step, output))
        client.download_url(first_url(output), path)
        File.chmod(0o600, path)
        outputs[step["id"]] = path
        {
          "id" => step["id"],
          "model" => model,
          "inputs" => step["inputs"].select { |name, _| RECORDABLE.include?(name) },
          "output" => File.basename(path)
        }
      end

      # A ceiling cannot bound a step whose price nobody knows. Refuse before the
      # first paid step rather than counting it as free.
      def require_priced_steps!(steps)
        unpriced = steps.select { |step| estimate_step(step).nil? }.map { |step| step["id"] }
        return if unpriced.empty?

        raise ArgumentError, "a budget cannot bound steps with no catalogue price: #{unpriced.join(", ")}"
      end

      def resolve_inputs(inputs, outputs, source, reference = nil)
        inputs.transform_values { |value| resolve_value(value, outputs, source, reference) }
      end

      def resolve_value(value, outputs, source, reference = nil)
        case value
        when String
          return value unless value.start_with?("$")

          name = value.delete_prefix("$")
          return source if name == "source"
          return reference if name == "reference"

          outputs.fetch(name) { raise ArgumentError, "unknown step reference $#{name}" }
        when Array
          value.map { |item| resolve_value(item, outputs, source, reference) }
        when Hash
          value.transform_values { |item| resolve_value(item, outputs, source, reference) }
        else
          value
        end
      end

      def upload_inputs(client, inputs, subject)
        inputs.transform_values { |value| upload_value(client, value, subject) }
      end

      def upload_value(client, value, subject)
        case value
        when String
          File.file?(value) ? client.upload_media(value, subject:) : value
        when Array
          value.map { |item| upload_value(client, item, subject) }
        else
          value
        end
      end

      def collect_refs(value, found = [])
        case value
        when String
          found << value.delete_prefix("$") if value.start_with?("$")
        when Array
          value.each { |item| collect_refs(item, found) }
        when Hash
          value.each_value { |item| collect_refs(item, found) }
        end
        found.uniq
      end

      # Best-effort estimate. models.yml carries explicit pricing only for the
      # MiniMax film engines; anything else reports unknown rather than a
      # number this code cannot defend.
      def estimate_step(step)
        return 0.0 if step["local"]

        pricing = Models.any_engine(step["model"])["pricing"]
        return nil unless pricing.is_a?(Hash)

        # The same figure the client reserves before the paid request, so a plan
        # and the spend guard cannot disagree about one clip.
        return Models.video_cost_usd(step["model"], step["inputs"]) if pricing["usd_per_second"]
        return Float(pricing["usd_per_image"]) if pricing["usd_per_image"]

        nil
      rescue StandardError
        nil
      end

      def graph_name(step, output)
        "#{step["id"]}#{media_extension(output, step["produces"])}"
      end

      def media_extension(output, produces)
        found = File.extname(first_url(output).to_s.split("?").first.to_s).downcase
        allowed = GRAPH_MEDIA.fetch(produces, GRAPH_MEDIA["image"])
        allowed.include?(found) ? found : allowed.first
      end

      def run_local(step, inputs, directory, force: false)
        case step["local"]
        when "degrade" then local_degrade(step, inputs, directory)
        when "assemble" then local_assemble(step, inputs, directory)
        when "gate" then local_gate(step, inputs, directory, force: force)
        else raise ArgumentError, "unknown local step #{step["local"]}"
        end
      end

      # The identity gate: a beautiful frame of the wrong face must not be fed
      # to the expensive stages. Judge.likeness is the same ArcFace gate the
      # selfie pipeline uses; --force is an explicit override for a live
      # pipeline test, never for delivery.
      def local_gate(_step, inputs, directory, force:)
        candidate = inputs.fetch("candidate") { raise ArgumentError, "gate needs a candidate" }
        reference = inputs.fetch("reference") { raise ArgumentError, "gate needs a reference" }
        require_relative "../photo/selfie/face_embed"
        result = Studio::Lora::Likeness.likeness(reference: reference, candidate: candidate)
        receipt = File.join(directory, "gate.json")
        File.write(receipt, JSON.pretty_generate(result))
        File.chmod(0o600, receipt)
        unless result["state"] == "PASS" || force
          raise ArgumentError,
                "likeness gate failed: #{result["state"]} (#{result["similarity"] || result["reason"]})"
        end

        candidate
      end

      def local_degrade(step, inputs, directory)
        media = inputs.fetch("media") { raise ArgumentError, "degrade needs a media path" }
        mode = (inputs["mode"] || "vhs").to_s
        ext = File.extname(media).downcase
        ext = ".mp4" unless GRAPH_MEDIA["video"].include?(ext) || GRAPH_MEDIA["image"].include?(ext)
        out = File.join(directory, "#{step["id"]}_#{mode}#{ext}")
        ffmpeg!(["-y", "-i", media, "-vf", degrade_filter(mode, inputs["intensity"]), "-c:a", "copy", out])
        File.chmod(0o600, out)
        out
      end

      def degrade_filter(mode, intensity)
        strength = (Float(intensity || 0.6) * 10).round.clamp(1, 10)
        case mode
        when "pixelate"
          "scale=iw/#{strength}:ih/#{strength}:flags=neighbor,scale=iw*#{strength}:ih*#{strength}:flags=neighbor"
        when "jpeg"
          "scale=iw/2:ih/2,scale=iw*2:ih*2"
        else
          "rgbashift=rh=#{strength}:bh=-#{strength},noise=alls=#{strength * 3}:allf=t+u,eq=saturation=1.3:contrast=1.1"
        end
      end

      def local_assemble(_step, inputs, directory)
        video = inputs.fetch("video") { raise ArgumentError, "assemble needs a video path" }
        audio = inputs["audio"]
        out = File.join(directory, inputs["out"] || "assembled.mp4")
        args = ["-y", "-i", video]
        args += if audio
                  ["-i", audio, "-c:v", "copy", "-c:a", "aac", "-shortest", out]
                else
                  ["-c", "copy", out]
                end
        ffmpeg!(args)
        File.chmod(0o600, out)
        out
      end

      def ffmpeg!(args)
        _stdout, stderr, status = Studio::Subprocess.capture3({}, "ffmpeg", *args, timeout: 900)
        raise ArgumentError, "ffmpeg failed: #{stderr.to_s.lines.last.to_s.strip}" unless status.success?

        true
      end
    end
  end
end
