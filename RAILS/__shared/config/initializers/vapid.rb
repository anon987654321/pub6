# frozen_string_literal: true

# Push credentials come from ENV (/etc/master.env on the VPS). Views read
# Shared::Vapid.public_key; the push jobs read this copy.
Rails.application.config.x.vapid = Shared::Vapid.webpush_options
