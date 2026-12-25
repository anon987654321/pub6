# frozen_string_literal: true

class SecurityAdvisory < ApplicationRecord
  # Engine-ize Shared
  include Shared::Notifiable
  include Shared::Reactable
  enum :severity, { low: 0, medium: 1, high: 2, critical: 3 }, default: :medium

  has_many :security_advisory_ports, dependent: :destroy
  has_many :ports, through: :security_advisory_ports

  validates :title, :severity, presence: true
  validates :identifier, uniqueness: true, allow_blank: true
  # source_url arrives from imported upstream NVD records and renders as the
  # href on ports/show. Treat the import as untrusted: only absolute http(s)
  # URLs may ship; anything else falls back to the derived nvd_url. absorb
  # normalizes at import so one poisoned record cannot fail the nightly run.
  # Anchored: make_regexp alone matches anywhere in the string, so a script URL
  # that contains an http(s) URL passed as an "absolute http(s) URL".
  HTTP_URL = /\A#{URI::DEFAULT_PARSER.make_regexp(%w[http https])}\z/.freeze
  validates :source_url, format: { with: HTTP_URL,
                                   message: "must be an absolute http(s) URL" }, allow_nil: true

  scope :recent, -> { order(published_at: :desc, updated_at: :desc) }
  scope :active, -> { where(resolved_at: nil) }

  # Two broadcasts to "bsdports:security_advisories" were here, both with no
  # partial (implicit to_partial_path resolved to
  # security_advisories/_security_advisory, and bsdports has no
  # app/views/security_advisories at all), no target, and no subscriber — nothing in
  # the app calls turbo_stream_from for that stream. Advisories render inside
  # ports/show.html.erb and arrive from the nightly NVD cross-reference, not from a
  # user action someone is watching for, so there is nothing a live prepend would
  # improve. Removed rather than wired.

  def nvd_url
    source_url.presence || (identifier.present? ? "https://nvd.nist.gov/vuln/detail/#{identifier}" : nil)
  end

  # Takes what a fresh NVD record knows: fills blanks, and a new score (with
  # its severity) always wins. Does not save.
  def absorb(attrs)
    self.title = attrs[:title] if title.blank?
    self.description = attrs[:description] if description.blank? && attrs[:description]
    self.published_at ||= attrs[:published_at]
    url = attrs[:source_url].to_s
    self.source_url ||= url if url.match?(HTTP_URL)
    assign_attributes(attrs.slice(:cvss_score, :severity).compact)
  end

  def cve?
    identifier.to_s.start_with?("CVE-")
  end
end
