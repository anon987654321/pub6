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

  scope :recent, -> { order(published_at: :desc, updated_at: :desc) }
  scope :active, -> { where(resolved_at: nil) }

  def nvd_url
    source_url.presence || (identifier.present? ? "https://nvd.nist.gov/vuln/detail/#{identifier}" : nil)
  end

  # Takes what a fresh NVD record knows: fills blanks, and a new score (with
  # its severity) always wins. Does not save.
  def absorb(attrs)
    self.title = attrs[:title] if title.blank?
    self.description = attrs[:description] if description.blank? && attrs[:description]
    self.published_at ||= attrs[:published_at]
    self.source_url ||= attrs[:source_url]
    assign_attributes(attrs.slice(:cvss_score, :severity).compact)
  end

  def cve?
    identifier.to_s.start_with?("CVE-")
  end
end
