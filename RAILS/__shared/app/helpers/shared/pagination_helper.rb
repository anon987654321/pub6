# frozen_string_literal: true

module Shared
  module PaginationHelper
    # This page at another page number, with everything else the reader asked
    # for kept: the search, the sort and every filter. url_for(page: 2) keeps
    # only the path, so page two of a filtered list was page two of all of it.
    #
    # Built from the path and to_query rather than url_for(query_parameters),
    # which would take a host from the query string.
    def page_path(number, param: :page)
      "#{request.path}?#{request.query_parameters.merge(param.to_s => number).to_query}"
    end
  end
end
