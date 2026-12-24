# frozen_string_literal: true

module Shared
  # Shape checks for the schema.org JSON-LD this tree emits.
  #
  # A structured-data block that omits a required field is invisible: the page
  # renders, the script parses, and the crawler silently drops the rich result.
  # These checks name the missing field instead. They run as warnings in the
  # page pipeline (a bad document must not take a page down) and as assertions
  # in the tests.
  #
  # No Rails, no gems: the same checks run in a view helper, a rake task and a
  # bare Ruby test.
  module JsonLd
    CONTEXT = "https://schema.org"

    class InvalidDocument < StandardError; end

    # The fields a consumer needs for each type this tree emits. Only the fields
    # whose absence loses the rich result; optional fields are not policed.
    REQUIRED = {
      "Article" => %w[headline],
      "BreadcrumbList" => %w[itemListElement],
      "FAQPage" => %w[mainEntity],
      "LocalBusiness" => %w[name],
      "Organization" => %w[name url],
      "Product" => %w[name],
      "SoftwareApplication" => %w[name operatingSystem],
      "WebSite" => %w[name url],
    }.freeze

    module_function

    # Combine documents into one @graph script. A page that describes three
    # things emits one block, not three blocks a consumer has to merge.
    def graph(*documents)
      items = documents.flatten.compact.map { |document| document.reject { |key, _| key == "@context" } }
      { "@context" => CONTEXT, "@graph" => items }
    end

    def valid?(document)
      errors(document).empty?
    end

    def errors(document)
      return ["document is not a Hash"] unless document.is_a?(Hash)
      return graph_errors(document) if document.key?("@graph")

      type_errors(document)
    end

    def validate!(document)
      problems = errors(document)
      return document if problems.empty?

      raise InvalidDocument, problems.join("; ")
    end

    def graph_errors(document)
      items = document["@graph"]
      return ["@graph is not a non-empty array"] unless items.is_a?(Array) && items.any?

      items.each_with_index.flat_map do |item, index|
        # @context sits on the graph, so an item inside it need not repeat it.
        type_errors(item, context_required: false).map { |problem| "@graph[#{index}]: #{problem}" }
      end
    end

    def type_errors(document, context_required: true)
      return ["item is not a Hash"] unless document.is_a?(Hash)

      problems = []
      context = document["@context"]
      problems << "missing @context" if context_required && context.nil?

      type = document["@type"]
      problems << "missing @type" if type.to_s.strip.empty?

      Array(REQUIRED[type]).each do |field|
        problems << "#{type} is missing #{field}" if blank?(document[field])
      end

      problems.concat(faq_errors(document)) if type == "FAQPage"
      problems.concat(breadcrumb_errors(document)) if type == "BreadcrumbList"
      problems
    end

    def faq_errors(document)
      Array(document["mainEntity"]).each_with_index.flat_map do |question, index|
        answer = question.is_a?(Hash) ? question["acceptedAnswer"] : nil
        missing = []
        missing << "question #{index} has no name" if blank?(question.is_a?(Hash) ? question["name"] : nil)
        missing << "question #{index} has no acceptedAnswer" if blank?(answer)
        missing << "question #{index} answer has no text" if answer.is_a?(Hash) && blank?(answer["text"])
        missing
      end
    end

    def breadcrumb_errors(document)
      Array(document["itemListElement"]).each_with_index.flat_map do |item, index|
        next ["breadcrumb #{index} is not a Hash"] unless item.is_a?(Hash)

        missing = []
        missing << "breadcrumb #{index} has no position" if blank?(item["position"])
        missing << "breadcrumb #{index} has no name" if blank?(item["name"])
        missing << "breadcrumb #{index} has no item" if blank?(item["item"])
        missing
      end
    end

    def blank?(value)
      value.nil? || (value.respond_to?(:empty?) && value.empty?)
    end

    private_class_method :graph_errors, :type_errors, :faq_errors, :breadcrumb_errors, :blank?
  end
end
