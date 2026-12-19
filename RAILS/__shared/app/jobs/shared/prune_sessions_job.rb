# frozen_string_literal: true

module Shared
  class PruneSessionsJob < ApplicationJob
    queue_as :bulk

    def perform
      ::Session.where("created_at < ?", ::Session::MAX_AGE.ago).in_batches.delete_all
    end
  end
end
