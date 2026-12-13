# frozen_string_literal: true

require "test_helper"

class MasterEmbedHelperTest < ActionView::TestCase
  include Shared::MasterEmbedHelper

  # These tests rewrite the shared MASTER embed config; a parallel worker runs
  # other apps' suites after this file in the same process, and a leaked
  # preview flag rendered brgen's guest root without its autostart parameter
  # (2026-12-13).
  setup do
    config = Rails.application.config.x
    @master_embed_config_before = %i[master_web_url master_web_preview master_web_preview_url]
                                 .to_h { |key| [key, config.public_send(key)] }
  end

  teardown do
    config = Rails.application.config.x
    @master_embed_config_before.each { |key, value| config.public_send("#{key}=", value) }
  end

  def test_master_web_url_reads_config
    Rails.application.config.x.master_web_url = "https://ai.example.test"
    assert_equal "https://ai.example.test", master_web_url
  end

  def test_embed_targets_credential_free_preview
    Rails.application.config.x.master_web_preview = true
    Rails.application.config.x.master_web_url = "https://ai.example.test"
    assert_equal "https://ai.example.test/preview", master_web_url(autostart: true, embed: true)
    assert_equal "https://ai.example.test", master_web_url
  end

  def test_preview_does_not_propagate_query_or_fragment
    Rails.application.config.x.master_web_preview = true
    Rails.application.config.x.master_web_url = "https://ai.example.test/?legacy=1#fragment"
    assert_equal "https://ai.example.test/preview", master_web_url(embed: true)
  end

  def test_native_origin_can_be_rehearsed_without_changing_legacy_origin
    config = Rails.application.config.x
    config.master_web_url = "https://legacy.example.test"
    config.master_web_preview_url = "https://native.example.test"
    config.master_web_preview = true
    assert_equal "https://native.example.test/preview", master_web_url(embed: true)
    assert_equal "https://native.example.test", master_web_url
    config.master_web_preview = false
    assert_equal "https://legacy.example.test", master_web_url
  end

  def test_legacy_embed_is_preserved_until_cutover
    Rails.application.config.x.master_web_preview = false
    Rails.application.config.x.master_web_url = "https://ai.example.test"
    assert_equal "https://ai.example.test?autostart=1&embed=1", master_web_url(autostart: true, embed: true)
  end

  # Through the key, not the English literal behind it: `master.embed_heading`
  # is translated ("AI-assistent" in nb), and the bare "AI" this asserted is the
  # helper last resort for an app with no locale entry at all. The apps default
  # to Norwegian, so asserting the literal made the translation a failure.
  def test_master_embed_title_falls_back_to_the_translation
    @master_embed_title = nil
    assert_equal I18n.t("master.embed_heading", default: I18n.t("master.title", default: "AI")),
                 master_embed_title
  end

  def test_master_embed_title_uses_instance_variable
    @master_embed_title = "Brgen"
    assert_equal "Brgen", master_embed_title
  end
end
