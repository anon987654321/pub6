# frozen_string_literal: true

require "minitest/autorun"
require "yaml"

class ArtworkPipelineContractTest < Minitest::Test
  ROOT = File.expand_path("..", __dir__)

  def test_onboarding_artwork_uses_shared_publication_boundary
    source = File.read(File.join(ROOT, "__shared/app/services/shared/onboarding_artwork.rb"))
    pipeline = File.read(File.join(ROOT, "__shared/app/services/shared/artwork_pipeline.rb"))
    assert_includes source, 'VERSION = "v2"'
    assert_includes source, "ArtworkPipeline.publish_remote"
    assert_includes source, 'source.start_with?("https://")'
    refute_includes source, 'source.start_with?("http://", "https://")'
    assert_includes pipeline, "Shared::OutboundHttp.request(uri, max_body: Shared::OutboundHttp::MAX_MEDIA_BODY)"
    assert_includes pipeline, "uri.is_a?(URI::HTTPS)"
    refute_includes pipeline, "URI.open"
  end

  def test_newsletter_replicate_requests_are_seeded_and_published_through_postpro
    source = File.read(File.join(ROOT, "__shared/app/services/shared/newsletter_visuals.rb"))
    assert_includes source, "seed:"
    assert_includes source, 'output_format: "webp"'
    assert_includes source, "ArtworkPipeline.publish_remote"
    assert_includes source, 'filename = "#{prefix.to_s.parameterize}-#{seed}.jpg"'
    assert_includes source, 'prediction_id = prediction["id"].to_s'
    assert_includes source, 'URI("https://api.replicate.com/v1/predictions/#{prediction_id}")'
    assert_includes source, "Shared::OutboundHttp.request"
    refute_includes source, 'prediction.dig("urls", "get")'
    refute_includes source, "Net::HTTP.start(uri.hostname"
  end

  def test_seed_ledger_is_append_only_and_hashed
    source = File.read(File.join(ROOT, "__shared/app/services/shared/artwork_pipeline.rb"))
    assert_includes source, "File::WRONLY | File::CREAT | File::APPEND"
    assert_includes source, 'Digest::SHA256.file(destination).hexdigest'
  end
end
