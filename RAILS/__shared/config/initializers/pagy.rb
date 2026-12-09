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

# Pagy renamed DEFAULT/items to OPTIONS/limit. Share the settings, not the key.
if Pagy.const_defined?(:OPTIONS)
  options = Pagy::OPTIONS
  limit_key = :limit
elsif Pagy.const_defined?(:DEFAULT) && Pagy::DEFAULT.respond_to?(:[]=)
  options = Pagy::DEFAULT
  limit_key = :items
end

if options
  options[limit_key] = 25
  # A stale page link asks for the last page instead of raising Pagy::RangeError.
  options[:overflow] = :last_page
  options[:link_extra] = 'data-turbo-prefetch="false" rel="prefetch"'
end
