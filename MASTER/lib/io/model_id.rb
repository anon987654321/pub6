# frozen_string_literal: true

module Master
  module Io
    # What a model id says about itself, read from its text alone. Routing, quota, the
    # dispatcher and the canary each kept their own prefix list, and the lists drifted:
    # one ollama check knew local_uncensored ids and the next did not. Anything that
    # needs configuration (a hosted endpoint, a CLI lane's binary) stays with its owner;
    # this answers only what the id's spelling settles.
    module ModelId
      module_function

      TRANSPORTS = {
        "agy:" => :agy, "web-chat:" => :web_chat, "ollama:" => :ollama, "ollama/" => :ollama,
        "local_uncensored:" => :nsfw, "local:" => :local_server, "replicate:" => :replicate,
        "gateway:" => :gateway
      }.freeze
      FREE_SUFFIXES = %w[:free :cloud -cloud].freeze

      # :agy, :web_chat, :ollama, :nsfw, :local_server, :replicate or :gateway, else nil:
      # a CLI, hosted or API id, which only configuration can tell apart.
      def transport(model)
        id = model.to_s
        return :agy if id == "agy"

        TRANSPORTS.each { |prefix, transport| return transport if id.start_with?(prefix) }
        nil
      end

      def agy?(model) = transport(model) == :agy
      def web_chat?(model) = transport(model) == :web_chat
      def ollama?(model) = transport(model) == :ollama
      def nsfw?(model) = transport(model) == :nsfw
      def local_server?(model) = transport(model) == :local_server
      def replicate?(model) = transport(model) == :replicate
      def gateway?(model) = transport(model) == :gateway

      # Served by the local Ollama daemon: its own ids and the uncensored local lane.
      def ollama_daemon?(model) = %i[ollama nsfw].include?(transport(model))

      # Runs on this machine: the Ollama daemon or a loopback server.
      def local?(model) = %i[ollama nsfw local_server].include?(transport(model))

      # A free-pool id by its suffix (:free, :cloud, -cloud).
      def free_suffix?(model) = model.to_s.end_with?(*FREE_SUFFIXES)

      # The text before ":" for a CLI or gateway id, else the vendor slug of an API id. Each
      # web-chat site is its own provider, since each has its own login and failure state.
      def provider(model)
        id = model.to_s
        return id.split(":", 2).first(2).join(":") if web_chat?(id)

        colon = id.index(":")
        slash = id.index("/")
        # Hosted ids are <gateway>:<vendor>/<model>; the gateway owns the quota even
        # though the upstream model id itself contains a slash.
        return id[0...colon].to_s if colon && (!slash || colon < slash)
        return id.split("/", 2).first.to_s if slash

        id.split("-", 2).first.to_s
      end

      # The quota boundary: every Ollama-daemon id shares one, everything else is its provider.
      def quota_lane(model) = ollama_daemon?(model) ? "ollama" : provider(model)
    end
  end
end
