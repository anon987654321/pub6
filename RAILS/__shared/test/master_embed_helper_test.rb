# frozen_string_literal: true

require "test_helper"

class MasterEmbedHelperTest < ActionView::TestCase
  include Shared::MasterEmbedHelper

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
