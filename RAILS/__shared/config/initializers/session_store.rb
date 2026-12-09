# frozen_string_literal: true

# One identity across a city's verticals.
#
# Every vertical is a subdomain of the same apex: markedsplass., dating., tv.,
# playlist., takeaway., maps., messenger. The cookie therefore carries
# domain: :all. That spans one city's subdomains and still never reaches
# another city's apex: lsangeles.com stays separate from brgen.no, even when a
# reader follows the city network link between them. A host-only cookie landed
# a visitor who signed in on brgen.no at markedsplass.brgen.no as a brand-new
# guest, with a different cart, dating profile and chat handle.
#
# secure: only in production. TLS terminates at relayd, so Rails never installs
# ActionDispatch::SSL and force_ssl cannot add the flag (assume_ssl redirects
# but does not flag cookies); without it _app_session would replay over plain
# HTTP. Development and test serve plain http://localhost, where a Secure
# cookie is dropped and every sign-in silently fails.
Rails.application.config.session_store :cookie_store,
  key: "_app_session",
  domain: :all,
  same_site: :lax,
  httponly: true,
  secure: Rails.env.production?
