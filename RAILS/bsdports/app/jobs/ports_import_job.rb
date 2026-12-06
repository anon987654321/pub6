# frozen_string_literal: true

class PortsImportJob < ApplicationJob
  queue_as :bulk

  # The nightly run and a manual rake import would otherwise write the same
  # rows at once. Six hours covers a full tarball import.
  limits_concurrency to: 1, key: "ports-import", duration: 6.hours, on_conflict: :discard

  def perform(platform_slug: "openbsd", tree_path: nil, use_ftp_fallback: true)
    # Every importer reads the OpenBSD tree or mirror, so an inactive platform
    # would be filled with OpenBSD ports under its own name.
    platform = Platform.active.find_by!(slug: platform_slug)
    emit("bsdports.import.started", platform: platform.slug, tree_path:)
    Rails.logger.info("bsdports import started platform=#{platform.slug} tree_path=#{tree_path}")

    result = Ports::Importer.call(platform:, tree_path:, use_ftp_fallback:)
    emit("bsdports.import.finished", platform: platform.slug, ports_count: result.ports_count, tree_path: result.tree_path)
  rescue StandardError => e
    emit("bsdports.import.failed", platform: platform_slug, error: e.message)
    raise
  end

  private

  # The event bus is optional in this app; the import runs without it.
  def emit(event, **payload)
    Shared::EventEmitter.call(event, **payload) if defined?(Shared::EventEmitter)
  end
end
