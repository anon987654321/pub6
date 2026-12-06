# frozen_string_literal: true

begin
  require "pagy/toolbox/paginators/method"
rescue LoadError
  nil
end

%w[overflow metadata].each do |extra|
  require "pagy/extras/#{extra}"
rescue LoadError
  nil
end

# Two Pagy shapes: OPTIONS takes :limit, the older DEFAULT takes :items. Both
# carry the same three settings.
if Pagy.const_defined?(:OPTIONS)
  pagy_options = Pagy::OPTIONS
  limit_key = :limit
elsif Pagy::DEFAULT.respond_to?(:[]=)
  pagy_options = Pagy::DEFAULT
  limit_key = :items
end

if pagy_options
  pagy_options[limit_key] = 25
  # A stale page link asks for the last page instead of raising Pagy::RangeError.
  pagy_options[:overflow] = :last_page
  pagy_options[:link_extra] = 'data-turbo-prefetch="false" rel="prefetch"'
end
