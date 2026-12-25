# frozen_string_literal: true

module Shared
  class PruneSessionsJob < ApplicationJob
    queue_as :bulk

    def perform
      # Session identity is deliberately city-agnostic (one session follows a
      # visitor across every city domain), so the prune crosses cities too.
      ::Session.unscoped.where("created_at < ?", ::Session::MAX_AGE.ago).in_batches.delete_all
    end
  end
end
