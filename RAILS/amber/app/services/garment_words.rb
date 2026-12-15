# frozen_string_literal: true

# What an owner writes about a garment, read as the rules read it.
#
# Every rule here matches English words: wool is folded, navy bridges a
# wardrobe, suede stays in when it rains. Amber's readers write Norwegian, and
# a coat of "ull" in "marineblå" met none of them. English returns the text
# with the English words it means beside it, so one rule serves both.
module GarmentWords
  # Norwegian compounds run together, so a stem is matched at the start of a
  # word and may go on: "ullfrakk", "linskjorte". "bomull" and "gull" end in
  # "ull" without being wool, which is why the stems are anchored.
  ENGLISH = {
    "wool" => /\b(?:ull|merinoull|lammeull|saueull)/,
    "cashmere" => /\bkasjmir/,
    "alpaca" => /\balpakka/,
    "cotton" => /\bbomull/,
    "silk" => /\bsilke/,
    "satin" => /\bsateng/,
    "linen" => /\blin(?:\b|skjorte|bukse|kjole|dress|blanding)/,
    "leather" => /\b(?:skinn|lær|skinnjakke)/,
    "suede" => /\bsemsk/,
    "shearling" => /\bsaueskinn/,
    "fur" => /\bpels/,
    "denim" => /\b(?:dongeri|ola)/,
    "viscose" => /\bviskose/,
    "knit" => /\bstrikk/,
    "sweat" => /\b(?:jogge|college)/,
    "shell" => /\b(?:skall|regn)/,
    "tailored" => /\bskreddersy/,
    "black" => /\b(?:svart|sort)\b/,
    "white" => /\bhvit/,
    "navy" => /\bmarine/,
    "grey" => /\bgrå/,
    "charcoal" => /\bkoks/,
    "brown" => /\bbrun/,
    "blue" => /\b(?:blå|lyseblå|mørkeblå)/,
    "green" => /\b(?:grønn|mørkegrønn|lysegrønn)/,
    "olive" => /\boliven/,
    "sage" => /\bsalvie/,
    "red" => /\b(?:rød|mørkerød)/,
    "burgundy" => /\bburgunder/,
    "pink" => /\brosa/,
    "purple" => /\blilla/,
    "yellow" => /\bgul(?:\b|t\b|e\b)/,
    "orange" => /\boransje/,
    "terracotta" => /\bterrakotta/,
    "gold" => /\bgull/,
    "silver" => /\bsølv/,
    "camel" => /\bkamel/,
    "cream" => /\bkrem/,
    "work" => /\b(?:jobb|arbeid|kontor)/,
    "casual" => /\b(?:hverdag|fritid)/,
    "formal" => /\b(?:fest|bryllup|pent)/,
    "gym" => /\btren/,
    "date" => /\bstevnemøte/,
    "travel" => /\breise/,
    "cold" => /\bkald/,
    "rain" => /\b(?:regn|byge|torden)/,
    "snow" => /\bsnø/,
    "wind" => /\b(?:vind|blås)/,
  }.freeze

  module_function

  def english(text)
    written = text.to_s.downcase
    meant = ENGLISH.filter_map { |word, pattern| word if pattern.match?(written) }
    [ written, *meant ].join(" ").strip
  end

  # The occasion a free-text field names, as Item::OCCASIONS spells it.
  def occasion(text)
    words = english(text).split(/[^[:alnum:]]+/)
    Item::OCCASIONS.find { |known| words.include?(known) }
  end
end
