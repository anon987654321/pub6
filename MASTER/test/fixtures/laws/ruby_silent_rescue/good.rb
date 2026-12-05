def load
  parse
rescue JSON::ParserError => e
  warn("load: #{e.message}")
  nil
end
