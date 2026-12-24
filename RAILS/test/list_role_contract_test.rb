# frozen_string_literal: true

require "minitest/autorun"

# role="listitem" replaces an element's own role. On a link it stops being
# announced as a link; on an article it is not allowed. A list is ul and li.
class ListRoleContractTest < Minitest::Test
  ROOT = File.expand_path("..", __dir__)
  VIEWS = Dir[File.join(ROOT, "{__shared,brgen,amber,bsdports}/**/app/views/**/*.erb")]

  def test_links_and_articles_keep_their_own_role
    offenders = VIEWS.select do |path|
      source = File.read(path, encoding: "UTF-8")
      source.match?(/<(?:a|article)\b[^>]*role="listitem"/) || source.match?(/link_to[^%]*role: "listitem"/m)
    end
    assert_empty offenders.map { |path| path.delete_prefix("#{ROOT}/") }
  end
end
