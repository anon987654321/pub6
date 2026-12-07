# frozen_string_literal: true

require "minitest/autorun"
require "set"
require_relative "engine_roots"

# Every form control needs an accessible name. The recorded `form_no_label` rule
# asked a different question -- "does this file contain a <label> element" -- and
# that is neither necessary nor sufficient.
#
# Not necessary: aria-label names a control perfectly well, and this tree uses it
# widely for icon-sized controls where a visible label would redesign the row.
# Ten of the eighteen recorded findings were already named that way.
#
# Not sufficient, which is the more interesting half. amber's AI forms had
# <label>Duration</label> sitting *beside* the select rather than wrapping it or
# carrying for=, so the label named nothing: the select read as unlabelled and
# clicking the word did not focus it. brgen's compose bar wraps three file inputs
# in labels whose only content is an aria-hidden icon, so the name computes to
# "" -- three consecutive "unlabelled file upload" announcements with nothing to
# tell them apart. title= is a tooltip, not a name.
#
# So this checks what the platform actually computes a name from: a <label for>,
# a wrapping <label> with text in it, aria-label, aria-labelledby, or -- for the
# Rails helpers this tree writes in -- f.label :attr, label_tag :name, a label
# helper's block, or a label_tag whose target matches the control's id:.
class FormControlNamesTest < Minitest::Test
  ROOT = File.expand_path("..", __dir__)

  SKIP_INPUT_TYPES = %w[hidden submit button image reset].freeze

  FORM_HELPERS = %w[
    text_field text_area email_field password_field number_field search_field
    telephone_field phone_field url_field date_field time_field datetime_field
    datetime_local_field month_field week_field color_field range_field
    file_field select collection_select grouped_collection_select
    time_zone_select collection_check_boxes collection_radio_buttons check_box
    radio_button rich_text_area
  ].freeze

  TAG_HELPERS = FORM_HELPERS.map { |h| "#{h}_tag" }.freeze

  def views
    own = %w[amber brgen bsdports __shared].flat_map { |app| Dir.glob(File.join(ROOT, app, "app/views/**/*.erb")) }
    @views ||= (own + engine_views).reject { |f| f.include?("/vendor/") }.sort
  end

  def engine_views
    Dir.glob(File.join(ROOT, EngineRoots::GLOB, "app/views/**/*.erb"))
  end

  # ERB blanked so a `>` inside <%= %> cannot terminate an HTML tag early. The
  # first version of this scan reported aria-labelled inputs as unnamed because
  # value="<%= params[:q] %>" closed the tag before aria-label was reached.
  def strip_erb(src)
    src.gsub(/<%.*?%>/m) { |m| " " * m.length }
  end

  Doc = Struct.new(:src, :stripped, :label_for, :helper_labels, :named_label_spans) do
    # Does a <label> with text of its own enclose this offset?
    def inside_named_label?(pos)
      named_label_spans.any? { |s| pos > s[:from] && pos < s[:to] }
    end

    def line_at(pos) = src[0...pos].count("\n") + 1
  end

  def read(path)
    src = File.read(path)
    stripped = strip_erb(src)
    Doc.new(
      src,
      stripped,
      stripped.scan(/<label[^>]*\bfor=["']([^"']+)/).flatten.to_set +
        src.scan(/(?:\.label|label_tag)\b[^%]*?\bfor:\s*["']([^"']+)/).flatten.to_set +
        src.scan(/label_tag\s*\(?\s*(?:"([^"]+)"|'([^']+)'|([a-z_]\w*)\b)/).flatten.compact.to_set,
      src.scan(/\.label\s+:([a-z_0-9]+)/).flatten.to_set +
        src.scan(/label_tag\s+[:"']([a-z_0-9]+)/).flatten.to_set,
      named_label_spans(src, stripped),
    )
  end

  # A wrapping <label> names its control only if it has text. brgen's compose bar
  # wraps a file input in a label whose sole content is an aria-hidden icon.
  def named_label_spans(src, stripped)
    spans = []
    stripped.to_enum(:scan, %r{<label\b[^>]*>(.*?)</label>}m).each do
      md = Regexp.last_match
      inner = src[md.begin(1), md[1].length].to_s
      text = inner.gsub(/<%.*?%>/m, " ").gsub(/<[^>]*>/m, " ")
      prints = text.strip.length.positive? ||
               inner.match?(/<%=\s*(?:t\(|.*?\.capitalize|.*?\.humanize)/m)
      spans << { from: md.begin(0), to: md.end(0) } if prints
    end
    spans + block_label_spans(src)
  end

  # `tag.label do`, `label_tag … do` and `f.label :x do` wrap their block the way
  # a literal <label> wraps its children; the block ends at its matching end.
  def block_label_spans(src)
    opener = /<%=\s*(?:tag\.label|label_tag|\w+\.label)\b[^%]*?\bdo\b[^%]*%>/m
    src.to_enum(:scan, opener).filter_map do
      from = Regexp.last_match.begin(0)
      to = block_end(src, Regexp.last_match.end(0))
      next unless to

      inner = src[from...to].sub(opener, "")
      text = inner.gsub(/<%.*?%>/m, " ").gsub(/<[^>]*>/m, " ")
      prints = text.strip.length.positive? || inner.match?(/<%=\s*t\(/)
      { from: from, to: to } if prints
    end
  end

  def block_end(src, pos)
    depth = 1
    tags = /<%-?=?\s*(?:end\b|(?:if|unless|case|while|until|for)\b|[^%]*?\bdo\b(?:\s*\|[^|]*\|)?\s*-?%>)/m
    src[pos..].to_enum(:scan, tags).each do
      md = Regexp.last_match
      depth += md[0].match?(/\A<%-?=?\s*end\b/) ? -1 : 1
      return pos + md.begin(0) if depth.zero?
    end
    nil
  end

  def unnamed_html_controls(doc)
    found = []
    doc.stripped.to_enum(:scan, /<(input|textarea|select)\b([^>]*)>/mi).each do
      md = Regexp.last_match # snapshot: the probes below reset Regexp.last_match
      tag = md[1].downcase
      at = md.begin(0)
      attrs = doc.src[at, md[0].length].to_s
      type = attrs[/\btype=["']?([a-z]+)/i, 1]&.downcase
      next if tag == "input" && SKIP_INPUT_TYPES.include?(type.to_s)
      next if attrs =~ /aria-label\s*=/ || attrs =~ /aria-labelledby\s*=/
      next if doc.inside_named_label?(at)

      id = attrs[/\bid=["']([^"']+)/, 1]
      next if id && doc.label_for.include?(id)

      found << "#{doc.line_at(at)}: <#{tag}#{type ? " type=#{type}" : ""}>"
    end
    found
  end

  def unnamed_helper_controls(doc)
    found = []
    doc.src.to_enum(:scan, /<%=?-?(.*?)-?%>/m).each do
      md = Regexp.last_match
      body = md[1]
      next if body.lstrip.start_with?("#")

      hit = body.match(/\b\w+\.(#{FORM_HELPERS.join("|")})\b\s*:([a-z_0-9]+)/) ||
            body.match(/\b(#{TAG_HELPERS.join("|")})\s*\(?\s*[:"']([a-z_0-9\[\]]+)/)
      next unless hit
      next if hit[1].start_with?("hidden")
      next if body =~ /aria:\s*\{[^}]*label/m || body =~ /aria-label/
      next if doc.inside_named_label?(md.begin(0))
      next if named_by_helper?(doc, body, hit[2])

      found << "#{doc.line_at(md.begin(0))}: #{hit[1]} :#{hit[2]}"
    end
    found
  end

  def named_by_helper?(doc, body, attr)
    return true if doc.helper_labels.include?(attr) || doc.label_for.include?(attr)

    # An explicit id: is what a <label for> points at, not the attribute name --
    # five selects all called :answers each need their own.
    # A variable or interpolated id matches the label_tag that names the same one.
    id = body.match(/\bid:\s*(?:["']([^"']+)["']|([a-z_]\w*))/)
    !id.nil? && doc.label_for.include?(id[1] || id[2])
  end

  def unnamed_controls(path)
    doc = read(path)
    unnamed_html_controls(doc) + unnamed_helper_controls(doc)
  end

  def test_the_scan_reaches_engine_views
    refute_empty views, "no views found — the glob is wrong, not the tree"
    assert (views & engine_views).any?,
           "engine views are missing, which is the blind spot that hid 57 views " \
           "when the brgen verticals moved"
  end

  def test_a_control_without_an_accessible_name_is_caught
    # Proves the check can fail: a select with no label of any kind.
    Dir.mktmpdir do |dir|
      path = File.join(dir, "probe.html.erb")
      File.write(path, "<div><%= f.select :season, Item::SEASONS %></div>\n")
      assert_equal ["1: select :season"], unnamed_controls(path)
    end
  end

  def test_a_label_beside_a_field_does_not_count_as_naming_it
    Dir.mktmpdir do |dir|
      beside = File.join(dir, "beside.html.erb")
      File.write(beside, "<label>Duration</label>\n<%= f.select :duration, [] %>\n")
      refute_empty unnamed_controls(beside),
                   "a <label> that neither wraps the field nor carries for= names nothing"

      wired = File.join(dir, "wired.html.erb")
      File.write(wired, "<%= f.label :duration, \"Duration\" %>\n<%= f.select :duration, [] %>\n")
      assert_empty unnamed_controls(wired)
    end
  end

  def test_a_block_label_names_its_control_only_when_it_prints_text
    Dir.mktmpdir do |dir|
      named = File.join(dir, "named.html.erb")
      File.write(named, "<%= tag.label do %>\n  <%= check_box_tag :accept_age %>\n  <%= t(\"legal.accept_age\") %>\n<% end %>\n")
      assert_empty unnamed_controls(named)

      empty = File.join(dir, "empty.html.erb")
      File.write(empty, "<%= tag.label do %>\n  <%= check_box_tag :accept_age %>\n<% end %>\n<p>Age</p>\n")
      refute_empty unnamed_controls(empty)
    end
  end

def test_a_label_tag_names_only_the_control_carrying_its_id
  Dir.mktmpdir do |dir|
    wired = File.join(dir, "wired.html.erb")
    File.write(wired, "<%= label_tag field_id, t(\"x\") %>\n<%= text_area_tag :details, nil, id: field_id %>\n")
    assert_empty unnamed_controls(wired)

    crossed = File.join(dir, "crossed.html.erb")
    File.write(crossed, "<%= label_tag field_id, t(\"x\") %>\n<%= text_area_tag :details, nil, id: other_id %>\n")
    refute_empty unnamed_controls(crossed)
  end
end

  def test_every_form_control_has_an_accessible_name
    offenders = views.filter_map do |path|
      rel = path.delete_prefix("#{ROOT}/")
      found = unnamed_controls(path)
      "#{rel}\n    #{found.join("\n    ")}" if found.any?
    end

    assert_empty offenders, <<~MSG.strip
      form controls with no accessible name:

        #{offenders.join("\n  ")}

      Give each one a <label for>, a wrapping <label> with text, an aria-label,
      or f.label :attr. A placeholder is not a name (it disappears on input) and
      neither is title=.
    MSG
  end
end

require "tmpdir"
