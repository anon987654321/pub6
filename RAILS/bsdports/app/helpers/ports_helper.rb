# frozen_string_literal: true

module PortsHelper
  # A dependency-graph node carries the id and pkgpath, which is all to_param needs.
  def graph_node_path(node)
    port_path(Port.new(id: node[:id], pkgpath: node[:pkgpath]))
  end

  # A port homepage as its host ("git-scm.com") with the full URL in title,
  # so a long homepage does not wrap across the definition list. A value
  # that is not an http(s) URL is printed as text, as before.
  def homepage_link(url)
    return url unless url.match?(%r{\Ahttps?://}i)

    host = URI.parse(url).host.presence || url
    link_to host.delete_prefix("www."), url, title: url, rel: "nofollow noopener noreferrer"
  rescue URI::InvalidURIError
    link_to url, url, rel: "nofollow noopener noreferrer"
  end

  # One sentence for the state of the last import. The landing, the header
  # above the listing and the empty list all say it, and three hand-written
  # copies had already drifted once - one said a clock time where the others
  # said "three hours ago", which is why the empty-line test exists. The
  # sentence now has one owner.
  def last_import_status(import = @last_import)
    return t("ports.never_imported") unless import

    t("ports.last_import",
      status: t("ports.import_status.#{import.status}", default: import.status),
      count: import.ports_count.to_i,
      when: time_ago_in_words(import.started_at))
  end

  # Every port listing is the same list - role, class, one row per port -
  # written out by hand on three surfaces, and the maintainer page's copy
  # had already lost its list role once. This is the one list.
  def port_list(id:, label:, ports:)
    tag.ul id: id, class: "port_list", role: "list", aria: { label: label } do
      safe_join ports.map { |port| render "ports/row", port: }
    end
  end

  # Stale means a year without an update. The row and the port page both
  # say it; one predicate keeps them agreeing on what a year is.
  def port_update_age(port)
    port.last_updated && (Date.current - port.last_updated).to_i
  end

  def port_stale?(age)
    age.present? && age > 365
  end

  # Review and comments need a session. A guest's press used to bounce to
  # sign-in with no word of why, so each gate names what it gates and
  # offers the same link.
  def guest_sign_in_prompt(message)
    tag.p link_to(message, new_session_path)
  end
end
