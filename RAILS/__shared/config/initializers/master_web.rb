# frozen_string_literal: true

Rails.application.config.x.master_web_url = ENV.fetch("MASTER_WEB_URL", "https://ai.brgen.no")
# The existing production service remains on the legacy contract until staged cutover.
Rails.application.config.x.master_web_preview = ENV["MASTER_WEB_PREVIEW"] == "1"
