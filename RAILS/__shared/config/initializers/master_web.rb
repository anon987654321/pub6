# frozen_string_literal: true

Rails.application.config.x.master_web_url = ENV.fetch("MASTER_WEB_URL", "https://ai.brgen.no")
# The existing production service remains on the legacy contract until staged cutover.
Rails.application.config.x.master_web_preview = ENV["MASTER_WEB_PREVIEW"] == "1"
# Optional independent native face origin. Never redirect paid API or ingress implicitly.
Rails.application.config.x.master_web_preview_url = ENV["MASTER_WEB_PREVIEW_URL"]
