# frozen_string_literal: true

require "minitest/autorun"

class RecoveryContractTest < Minitest::Test
  ROOT = File.expand_path("../..", __dir__)

  def test_idempotency_releases_failed_mutation_lock
    source = File.read(File.join(ROOT, "RAILS/__shared/app/controllers/concerns/shared/idempotency.rb"))
    assert_includes source, 'if response.status >= 500'
    assert_includes source, "Rails.cache.delete(@idempotency_claim) if @idempotency_claim && !@idempotency_stored"
    # Rack's name for the X-Idempotency-Key header pwa_runtime.js sends on replay.
    assert_includes source, '"HTTP_X_IDEMPOTENCY_KEY"'
  end
end
