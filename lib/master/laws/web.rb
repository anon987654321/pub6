# frozen_string_literal: true

module Master
  Law.define("html_img_alt", principle: "STRUCTURE", files: ["*.{html,erb}"]) do |text|
    Law.matching(text, /<img\b(?![^>]*\balt\s*=)[^>]*>/i, "image without alt text (use alt=\"\" if decorative)")
  end

  Law.define("html_lang", principle: "STRUCTURE", files: ["*.{html,erb}"]) do |text|
    Law.matching(text, /<html\b(?![^>]*\blang\s*=)/i, "document does not declare its language")
  end

  Law.define("css_important", principle: "CSS", files: ["*.{css,scss}"]) do |text|
    Law.matching(text, /!important/, "!important overrides the cascade layers")
  end

  Law.define("js_debug", principle: "LINT_BEAUTIFY", files: ["*.{js,mjs,ts}"]) do |text|
    Law.matching(text, /^\s*(console\.(log|debug)\(|debugger;?\s*$)/, "debug output left in source")
  end

  Law.define("norwegian_em_dash", principle: "DASHES", files: ["*{nb,no}.yml", "*.{nb,no}.*"]) do |text|
    Law.matching(text, /—/, "em dash in Norwegian copy; use a spaced en dash")
  end
end
