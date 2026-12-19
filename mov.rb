#!/usr/bin/env ruby
# frozen_string_literal: true

# mov — find decent recent movies and download their magnets, automatically.
#
# Run with no arguments: walks the curated post-2024 acclaimed shelf, resolves
# magnet URIs (direct arg > ./mov-magnets > embedded MAGNETS), and pulls up to
# 2 at a time via aria2c into the same folder as mov.rb.
#
#   ruby mov.rb                              # automatic: download top 2
#   ruby mov.rb us new 2025 movies           # automatic: year-filtered
#   ruby mov.rb 'download "Anora"'           # automatic: named title
#   ruby mov.rb magnet:?xt=urn:btih:...      # automatic: direct magnet
#
# Add magnets to ./mov-magnets (Title|magnet:?xt=...) next to mov.rb so the
# shelf pulls for real. Entries without a magnet report where they stream.

require "uri"
require "net/http"
require "json"
require "cgi"
require "fileutils"

module Mov
  module_function

  BASE_DIR = Dir.pwd
  MAGNET_DIR = BASE_DIR
  MAGNETS_FILE = File.join(BASE_DIR, "mov-magnets")
  SEEN_FILE = File.join(BASE_DIR, "mov-seen")
  STAGING_DIR = File.join(BASE_DIR, "mov-staging")

  DISK_FLOOR = 500 * 1024 * 1024  # 500 MB
  @aria_pids = []

  FEW = 2
  BUNCH = 2

  SHELF_AS_OF = "November 2026"
  SHELF_FLOOR = 2024

  MAGNET_RE = %r{\Amagnet:\?xt=}i

  MOVIE_RE = /\b(?:movies?|films?|cinema|flicks?|gems?)\b/i.freeze
  SERIES_RE = /\b(?:series|episodes?|seasons?|sitcoms?|tv\s+shows?|television)\b/i.freeze
  TITLE_QUOTE_RE = /["“]([^"”]{2,120})["”]/.freeze
  RECENT_YEAR_RE = /\b(20[2-9]\d)\b/.freeze

  STOPWORDS = %w[
    grab download fetch get find pick pull us me some few bunch heap pile
    lots many one two three four five six seven eight nine ten new latest
    fresh recent recently movies movie films film cinema flick flicks
    series episodes episode seasons season sitcoms sitcom tv shows show
    television please wanna want see watch and a an for from with put onto
    my our the queue post after since acclaimed acclaim gem gems indie
    hidden masterpiece best top critically streaming oscar award winning
  ].freeze

  NUMBER_WORDS = {
    "one" => 1, "two" => 2, "three" => 3, "four" => 4, "five" => 5,
    "six" => 6, "seven" => 7, "eight" => 8, "nine" => 9, "ten" => 10,
  }.freeze

  SHELF = [
    { title: "Sinners", year: 2025, kind: :film, where: "HBO Max",
      note: "Coogler's juke-joint vampire smash, the critics' best-of-2025 pick",
      tags: %w[horror vampire music drama] },
    { title: "One Battle After Another", year: 2025, kind: :film, where: "HBO Max",
      note: "Paul Thomas Anderson's revolutionary chase, nine Golden Globe nominations",
      tags: %w[thriller drama action comedy] },
    { title: "Anora", year: 2024, kind: :film, where: "Hulu",
      note: "Palme d'Or 2024; Best Picture, Director and Actress at the 2025 Oscars",
      tags: %w[drama comedy romance indie] },
    { title: "The Substance", year: 2024, kind: :film, where: "MUBI, Hulu",
      note: "Cannes best-screenplay body horror with Demi Moore",
      tags: %w[horror drama satire sci-fi] },
    { title: "Project Hail Mary", year: 2026, kind: :film, where: "Prime Video",
      note: "the year's best-reviewed sci-fi hit, streaming since summer",
      tags: %w[sci-fi adventure space drama] },
    { title: "It Was Just an Accident", year: 2025, kind: :film, where: "Hulu, Kanopy (free with a library card)",
      note: "Jafar Panahi's Palme d'Or winner",
      tags: %w[drama indie thriller] },
    { title: "Secret Mall Apartment", year: 2024, kind: :film, where: "Netflix",
      note: "Vulture top-ten doc: eight artists secretly lived inside a mall for four years",
      tags: %w[documentary indie gem art] },
    { title: "Sentimental Value", year: 2025, kind: :film, where: "Prime Video (rent)",
      note: "Joachim Trier's Cannes Grand Prix family drama",
      tags: %w[drama indie family] },
    { title: "Frankenstein", year: 2025, kind: :film, where: "Netflix",
      note: "del Toro's Gothic Netflix adaptation",
      tags: %w[horror gothic drama] },
    { title: "Flow", year: 2024, kind: :film, where: "Max",
      note: "wordless Latvian indie that took the animated-feature Oscar",
      tags: %w[animation indie gem fantasy] },
    { title: "The Brutalist", year: 2024, kind: :film, where: "Max",
      note: "Venice Silver Lion epic, three 2025 Oscars",
      tags: %w[drama epic architecture] },
    { title: "Conclave", year: 2024, kind: :film, where: "Peacock",
      note: "papal thriller, adapted-screenplay Oscar",
      tags: %w[thriller drama mystery] },
    { title: "A Real Pain", year: 2024, kind: :film, where: "Hulu",
      note: "Eisenberg's Oscar-winning dramedy of grief and heritage",
      tags: %w[drama comedy indie] },
    { title: "All We Imagine as Light", year: 2024, kind: :film, where: "Max",
      note: "Cannes Grand Prix Mumbai nocturne",
      tags: %w[drama indie romance] },
    { title: "Dune: Part Two", year: 2024, kind: :film, where: "Max",
      note: "Villeneuve's sandworm epic, 2025 Oscar winner",
      tags: %w[sci-fi adventure epic] },
    { title: "The Wild Robot", year: 2024, kind: :film, where: "Peacock",
      note: "DreamWorks' widely loved robot fable",
      tags: %w[animation family sci-fi] },
    { title: "Challengers", year: 2024, kind: :film, where: "Prime Video",
      note: "Guadagnino's tennis love triangle",
      tags: %w[drama romance sports] },
    { title: "A Complete Unknown", year: 2024, kind: :film, where: "Hulu, Disney+",
      note: "Chalamet sings as Bob Dylan",
      tags: %w[music drama biography] },
    { title: "Nosferatu", year: 2024, kind: :film, where: "Peacock",
      note: "Eggers's gothic vampire remake",
      tags: %w[horror gothic drama] },
    { title: "Longlegs", year: 2024, kind: :film, where: "Hulu",
      note: "Neon's serial-killer horror phenomenon",
      tags: %w[horror thriller crime] },
    { title: "Wicked", year: 2024, kind: :film, where: "Peacock",
      note: "the stage sensation's screen first act",
      tags: %w[musical fantasy family] },
    { title: "Emilia Pérez", year: 2024, kind: :film, where: "Netflix",
      note: "Cannes jury-prize musical thriller",
      tags: %w[musical drama crime] },
    { title: "Train Dreams", year: 2025, kind: :film, where: "Netflix",
      note: "underseen plainspoken Americana gem",
      tags: %w[drama indie gem history] },
    { title: "Griffin in Summer", year: 2024, kind: :film, where: "Prime Video (rent)",
      note: "a fourteen-year-old playwright's summer, 2025's beloved underseen comedy",
      tags: %w[comedy indie gem] },
    { title: "Adolescence", year: 2025, kind: :series, where: "Netflix",
      note: "the one-shot crime drama that became 2025's biggest breakout",
      tags: %w[drama crime] },
    { title: "Pluribus", year: 2025, kind: :series, where: "Apple TV",
      note: "Vince Gilligan's acclaimed new series",
      tags: %w[sci-fi drama thriller] },
    { title: "The Pitt", year: 2025, kind: :series, where: "HBO Max",
      note: "Emmy-winning ER-shift drama",
      tags: %w[drama medical] },
    { title: "Severance", year: 2025, kind: :series, where: "Apple TV",
      note: "season two of the office-split thriller",
      tags: %w[sci-fi thriller mystery] },

    # Malaysian cinema, 2025–2026: acclaimed Malay / Bahasa Melayu titles
    # (with English subtitles), award-winning and recent.
    { title: "Blood Brothers: Bara Naga", year: 2025, kind: :film, where: "Netflix", imdb: "tt32369229",
      note: "Syafiq Yusof/Abhilash Chandra gangster action, RM73.6M box office, six FFM34 wins",
      tags: %w[action malaysia malay] },
    { title: "Ejen Ali 2", year: 2025, kind: :film, where: "streaming", imdb: "tt33381728",
      note: "animated feature, RM59.3M box office record",
      tags: %w[animation action malaysia malay] },
    { title: "Keluang Man", year: 2025, kind: :film, where: "cinemas", imdb: "tt28648248",
      note: "first big-budget local live-action superhero film in years",
      tags: %w[action superhero malaysia malay] },
    { title: "Babah", year: 2025, kind: :film, where: "streaming", imdb: "tt33334393",
      note: "FFM34 Best Film, deaf father and paralysed daughter",
      tags: %w[malaysia malay] },
    { title: "Badak", year: 2025, kind: :film, where: "streaming", imdb: "tt37536961",
      note: "Raihan Halim; deaf single father raising his daughter",
      tags: %w[malaysia malay] },
    { title: "Mencari Ramlee", year: 2025, kind: :film, where: "cinemas", imdb: "tt27897839",
      note: "P. Ramlee tribute starring Tony Eusoff",
      tags: %w[malaysia malay] },
    { title: "Soloz: Game of Life", year: 2025, kind: :film, where: "cinemas", imdb: "tt32591435",
      note: "esports biopic of Muhammad Faris bin Zakaria",
      tags: %w[malaysia malay] },
    { title: "Bidadari", year: 2024, kind: :film, where: "streaming",
      note: "Malaysian family drama about faith and forgiveness",
      tags: %w[malaysia malay drama] },
    { title: "Mencari Nani", year: 2024, kind: :film, where: "cinemas",
      note: "Malaysian drama about a mother's search",
      tags: %w[malaysia malay drama] },
    { title: "Harimau Malaya", year: 2025, kind: :film, where: "streaming",
      note: "Malaysian sports drama inspired by national football",
      tags: %w[malaysia malay drama sport] },
    { title: "Armand", year: 2024, kind: :film, where: "MUBI",
      note: "Halfdan Ullmann Tøndel's Cannes Camera d'Or psychological drama",
      tags: %w[norway norwegian drama europe european] },

    # European cinema, 2024–2026: acclaimed titles now streaming
    { title: "Parthenope", year: 2024, kind: :film, where: "streaming",
      note: "Paolo Sorrentino's Naples-set odyssey of beauty and desire",
      tags: %w[italy italian drama europe european] },
    { title: "Kinds of Kindness", year: 2024, kind: :film, where: "streaming",
      note: "Yorgos Lanthimos's triptych of control and liberation",
      tags: %w[ireland uk english drama europe european] },
    { title: "Civil War", year: 2024, kind: :film, where: "streaming",
      note: "Alex Garland's dystopian road war across a fractured America",
      tags: %w[uk english thriller drama europe european] },
    { title: "Back to Black", year: 2024, kind: :film, where: "streaming",
      note: "Sam Taylor-Johnson's Amy Winehouse biopic",
      tags: %w[uk english music drama europe european] },
    { title: "Wicked Little Letters", year: 2024, kind: :film, where: "streaming",
      note: "British mystery-comedy of scandalous anonymous letters",
      tags: %w[uk english comedy mystery europe european] },

    # Recent international blockbusters, 2025–2026
    { title: "Final Destination: Bloodlines", year: 2025, kind: :film, where: "HBO Max",
      note: "Newest entry in the death-hunts-you franchise",
      tags: %w[us english horror thriller international] },
    { title: "Lilo & Stitch", year: 2025, kind: :film, where: "Disney+",
      note: "Live-action remake of the Disney classic",
      tags: %w[us english family adventure international] },
    { title: "Superman", year: 2026, kind: :film, where: "HBO Max",
      note: "James Gunn's DC Universe reboot",
      tags: %w[us english superhero action international] },
    { title: "A Minecraft Movie", year: 2025, kind: :film, where: "HBO Max",
      note: "Video-game adaptation starring Jack Black",
      tags: %w[us english family adventure international] },
    { title: "How to Train Your Dragon", year: 2025, kind: :film, where: "Netflix",
      note: "Live-action remake of the DreamWorks animated film",
      tags: %w[us english family adventure international] },

    # Critically acclaimed indie gems, sci-fi, comedy — streaming Dec 2026
    { title: "Furiosa: A Mad Max Saga", year: 2024, kind: :film, where: "streaming",
      note: "George Miller's post-apocalyptic sci-fi action prequel",
      tags: %w[sci-fi action adventure international] },
    { title: "A Different Man", year: 2024, kind: :film, where: "streaming",
      note: "Indie dark comedy about identity and transformation",
      tags: %w[comedy drama indie] },
    { title: "I Saw the TV Glow", year: 2024, kind: :film, where: "streaming",
      note: "Jane Schoenbrun's acclaimed indie horror",
      tags: %w[horror drama indie] },
    { title: "The Bikeriders", year: 2024, kind: :film, where: "streaming",
      note: "Jeff Nichols' 1960s motorcycle club drama",
      tags: %w[drama crime international] },
    { title: "Thelma", year: 2024, kind: :film, where: "streaming",
      note: "June Squibb-led indie action-comedy",
      tags: %w[comedy action indie] },
    { title: "Saturday Night", year: 2024, kind: :film, where: "streaming",
      note: "Jason Reitman's comedy about SNL's first episode",
      tags: %w[comedy drama international] },
    { title: "Good One", year: 2024, kind: :film, where: "streaming",
      note: "India Donaldson's acclaimed indie coming-of-age drama",
      tags: %w[drama indie] },

    # Rotten Tomatoes Certified Fresh — streaming Dec 2026 (90%+ Tomatometer)
    # Movies
    { title: "Pillion", year: 2025, kind: :film, where: "streaming",
      note: "RT 100% — Harry Lighton's directorial debut, unconventional romance",
      tags: %w[drama romance indie europe european] },
    { title: "Young Mothers", year: 2025, kind: :film, where: "streaming",
      note: "RT 95% — Dardenne brothers, shelter mothers character study",
      tags: %w[drama indie europe european] },
    { title: "OBEX", year: 2025, kind: :film, where: "streaming",
      note: "RT 96% — Albert Birney, pre-internet 1987 odyssey",
      tags: %w[sci-fi indie drama] },
    { title: "A Poet", year: 2025, kind: :film, where: "streaming",
      note: "RT 100% — Simón Mesa Soto, Medellín failed writer dark comedy",
      tags: %w[comedy drama indie] },
    { title: "Obsession", year: 2025, kind: :film, where: "streaming",
      note: "RT 93% — dark sinister wish-granting tale",
      tags: %w[horror thriller drama] },
    { title: "The Furious", year: 2025, kind: :film, where: "streaming",
      note: "RT 97% — revenge rampage action",
      tags: %w[action thriller drama international] },
    { title: "All of a Sudden", year: 2026, kind: :film, where: "streaming",
      note: "RT 92% — dinner party marriage thriller",
      tags: %w[thriller drama indie] },
    { title: "Resident Evil", year: 2026, kind: :film, where: "Netflix",
      note: "RT 96% — Zach Cregger video game horror",
      tags: %w[horror sci-fi action international] },
    { title: "Send Help", year: 2026, kind: :film, where: "Hulu",
      note: "RT 92% — Sam Raimi, Rachel McAdams, Dylan O'Brien",
      tags: %w[horror comedy thriller international] },
    { title: "Shaun the Sheep: The Beast of Mossy Bottom", year: 2026,
      kind: :film, where: "streaming",
      note: "RT 99% — Aardman animation",
      tags: %w[animation family comedy] },
    { title: "Ray Gunn", year: 2026, kind: :film, where: "streaming",
      note: "RT 90% — Brad Bird, Sam Rockwell, Scarlett Johansson",
      tags: %w[animation sci-fi comedy international] },

    # New to streaming — late 2025 / 2026 (Netflix, HBO Max, Hulu, Apple TV)
    { title: "The Accountant 2", year: 2025, kind: :film, where: "Prime Video",
      note: "Ben Affleck returns as Christian Wolff",
      tags: %w[action thriller us english international] },
    { title: "A Working Man", year: 2025, kind: :film, where: "Netflix",
      note: "Jason Statham action thriller",
      tags: %w[action thriller us english international] },
    { title: "Novocaine", year: 2025, kind: :film, where: "Hulu",
      note: "Jack Quaid action comedy",
      tags: %w[action comedy us english international] },
    { title: "The Amateur", year: 2025, kind: :film, where: "HBO Max",
      note: "Rami Malek spy thriller",
      tags: %w[thriller spy us english international] },
    { title: "Drop", year: 2025, kind: :film, where: "Hulu",
      note: "Meghann Fahy thriller",
      tags: %w[thriller horror us english international] },
    { title: "The Ritual", year: 2026, kind: :film, where: "Netflix",
      note: "Dark fantasy horror",
      tags: %w[horror fantasy us english international] },
    { title: "Taskmaster", year: 2026, kind: :series, where: "Apple TV",
      note: "Comedy competition series",
      tags: %w[comedy us english international] },
    { title: "The Beast in Me", year: 2026, kind: :series, where: "Netflix",
      note: "Thriller series",
      tags: %w[thriller drama us english international] },
    { title: "Down Cemetery Road", year: 2026, kind: :series, where: "Apple TV",
      note: "Thriller series",
      tags: %w[thriller drama us english international] },
    { title: "Chain-Gang All-Stars", year: 2026, kind: :series, where: "Hulu",
      note: "Dystopian drama series",
      tags: %w[drama sci-fi us english international] },

    # Series
    { title: "Alien: Earth", year: 2025, kind: :series, where: "Hulu",
      note: "RT 94% — Noah Hawley Alien prequel",
      tags: %w[sci-fi horror thriller international] },
    { title: "The Studio", year: 2025, kind: :series, where: "Apple TV",
      note: "RT 92% — Seth Rogen comedy about a movie studio",
      tags: %w[comedy industry international] },
    { title: "The Chair Company", year: 2025, kind: :series, where: "streaming",
      note: "RT 100% — Golden Tomato winner",
      tags: %w[comedy drama indie] },
    { title: "Murderbot", year: 2025, kind: :series, where: "streaming",
      note: "RT 95% — sci-fi security android series",
      tags: %w[sci-fi comedy action] },
    { title: "Task", year: 2025, kind: :series, where: "streaming",
      note: "RT 96% — new series",
      tags: %w[drama thriller] },
    { title: "The Lowdown", year: 2025, kind: :series, where: "streaming",
      note: "RT 98% — new series",
      tags: %w[drama comedy] },
    { title: "Long Story Short", year: 2025, kind: :series, where: "streaming",
      note: "RT 100% — Golden Tomato winner",
      tags: %w[comedy romance indie] },
    { title: "Common Side Effects", year: 2025, kind: :series, where: "streaming",
      note: "RT 100% — animated comedy",
      tags: %w[animation comedy] },
    { title: "Code of Silence", year: 2025, kind: :series, where: "streaming",
      note: "RT 100% — Golden Tomato winner",
      tags: %w[drama thriller mystery] },
    { title: "Cupertino", year: 2025, kind: :series, where: "streaming",
      note: "RT 100% — Mike Colter legal procedural satire",
      tags: %w[drama comedy legal international] },
    { title: "Widow's Bay", year: 2026, kind: :series, where: "Apple TV",
      note: "RT 98% — Matthew Rhys horror-comedy",
      tags: %w[horror comedy mystery international] },
    { title: "The Pitt", year: 2025, kind: :series, where: "HBO Max",
      note: "RT 99% — Noah Wyle ER-shift drama, season 2",
      tags: %w[drama medical] },
    { title: "Hacks", year: 2025, kind: :series, where: "HBO Max",
      note: "RT 100% — Jean Smart final season comedy",
      tags: %w[comedy drama] },
    { title: "Adults", year: 2026, kind: :series, where: "Hulu",
      note: "RT 100% — Gen Z friendship comedy",
      tags: %w[comedy drama] },
    { title: "Slow Horses", year: 2026, kind: :series, where: "Apple TV",
      note: "RT 100% — Gary Oldman espionage, season 6",
      tags: %w[drama thriller spy] },
    { title: "Furious", year: 2026, kind: :series, where: "Hulu",
      note: "RT 99% — serial killer drama miniseries",
      tags: %w[drama thriller crime] },
  ].freeze

  MAGNETS = {}.freeze

  CINEMETA  = "https://v3-cinemeta.strem.io"
  TORRENTIO = "https://torrentio.strem.fun"
  HTTP_TIMEOUT = 15

  COMPACT_TRACKERS = %w[
    udp://tracker.opentrackr.org:1337/announce
    udp://open.stealth.si:80/announce
    udp://tracker.torrent.eu.org:451/announce
    http://tracker.opentrackr.org:1337/announce
    https://tracker.pmman.tech:443/announce
  ].freeze

  CAM_RE    = /\b(cam|hdcam|camrip|hdts|\bts\b|telesync|telecine|dvdscr|screener|scr)\b/i
  DUBBED_RE = /\b(dubbed|truefrench|\bvf\b|vff)\b/i

  # ---- HTTP / Torrentio / Cinemeta ----

  def http_get_json(url_str, timeout: HTTP_TIMEOUT)
    uri = URI(url_str)
    req = Net::HTTP::Get.new(uri)
    req["User-Agent"] = "Mozilla/5.0 (compatible; mov/2.0)"
    res = Net::HTTP.start(uri.host, uri.port,
                          use_ssl: uri.scheme == "https",
                          open_timeout: timeout,
                          read_timeout: timeout) { |h| h.request(req) }
    return nil unless res.is_a?(Net::HTTPSuccess)
    JSON.parse(res.body)
  rescue StandardError
    nil
  end

  def normalize_title(t)
    t.to_s.downcase.gsub(/[^a-z0-9]/, "")
  end

  def metadata_year(meta)
    meta["releaseInfo"]&.to_i.then { |y| y&.positive? ? y : nil } ||
      meta["year"]&.to_i.then { |y| y&.positive? ? y : nil } ||
      meta["released"]&.match(/\b(20\d\d)\b/)&.captures&.first&.to_i
  end

  def cinemeta_search(title, year)
    data = http_get_json("#{CINEMETA}/catalog/movie/top/search=#{CGI.escape(title)}.json")
    return nil unless data.is_a?(Hash)
    hits = Array(data["metas"]).select do |m|
      m.is_a?(Hash) && m["id"].to_s.match?(/\Att\d+\z/) &&
        normalize_title(m["name"]) == normalize_title(title) &&
        (!year || metadata_year(m) == year)
    end
    # Relax year match if strict match found nothing
    if hits.empty? && year
      hits = Array(data["metas"]).select do |m|
        m.is_a?(Hash) && m["id"].to_s.match?(/\Att\d+\z/) &&
          normalize_title(m["name"]) == normalize_title(title)
      end
    end
    hits.first&.dig("id")
  end

  def torrentio_streams(imdb_id, kind = :film)
    path = kind == :series ? "series" : "movie"
    data = http_get_json("#{TORRENTIO}/stream/#{path}/#{imdb_id}.json")
    return [] unless data.is_a?(Hash) && data["streams"].is_a?(Array)
    data["streams"]
  end

  def episode_from_title(title)
    return nil unless title.is_a?(String)
    m = title.match(/S(\d+)E(\d+)/i)
    return nil unless m
    { season: m[1].to_i, episode: m[2].to_i }
  end

  def extract_infohash(stream)
    h = stream["infoHash"].to_s
    return h.downcase if h.match?(/\A[a-fA-F0-9]{40}\z/)
    url = stream["url"].to_s
    return nil unless url.start_with?("magnet:")
    uri = URI(url)
    q = uri.query || uri.opaque.to_s.sub(/\A\?/, "")
    URI.decode_www_form(q).each do |k, v|
      next unless k == "xt" && v.match?(/\Aurn:btih:/i)
      candidate = v.sub(/\Aurn:btih:/i, "")
      return candidate.downcase if candidate.match?(/\A[a-fA-F0-9]{40}\z/)
    end
    nil
  rescue URI::InvalidURIError, ArgumentError
    nil
  end

  def score_stream_simple(stream)
    return nil unless stream.is_a?(Hash)
    title = stream["title"].to_s
    return nil if title.match?(CAM_RE) || title.match?(DUBBED_RE)
    hash = extract_infohash(stream)
    return nil unless hash
    res = if    title.match?(/\b(2160p|4k|uhd)\b/i) then 2160
           elsif title.match?(/\b(1080p|fhd)\b/i)   then 1080
           elsif title.match?(/\b(720p|hd)\b/i)      then 720
           elsif title.match?(/\b(480p|sd)\b/i)       then 480
           end
    return nil unless [480, 720, 1080].include?(res)
    seeds = stream["seeds"].to_i
    seeds = title[/👤\s*(\d+)/, 1].to_i if seeds.zero?
    score = { 720 => 100, 480 => 80, 1080 => 60 }.fetch(res, 0)
    score += [5 * Math.log2(seeds + 1), 35].min
    score -= 25 if seeds < 3
    { score: score, hash: hash, title: title, res: res, seeds: seeds }
  end

  def pick_best_stream(streams)
    scored = streams.filter_map { |s| score_stream_simple(s) }
    scored.max_by { |s| s[:score] }
  end

  def build_magnet(hash, name)
    tr = COMPACT_TRACKERS.map { |t| "tr=#{CGI.escape(t)}" }.join("&")
    "magnet:?xt=urn:btih:#{hash}&dn=#{CGI.escape(name)}&#{tr}"
  end

  def torrentio_lookup(entry)
    title   = entry[:title]
    year    = entry[:year]
    imdb_id = entry[:imdb]
    unless imdb_id
      print "mov0: #{title} — cinemeta... "
      imdb_id = cinemeta_search(title, year)
      unless imdb_id
        puts "not found"
        return nil
      end
      print "#{imdb_id} "
    end
    print "mov0: #{title} — torrentio #{imdb_id}... "
    streams = torrentio_streams(imdb_id, entry[:kind])
    if streams.empty?
      puts "no streams"
      return nil
    end

    if entry[:kind] == :series
      eps = streams.filter_map do |s|
        ep = episode_from_title(s["title"].to_s)
        next unless ep && ep[:season] == 1 && [1, 2].include?(ep[:episode])
        { ep: ep, stream: s }
      end
      best_per_ep = {}
      eps.each do |item|
        key = item[:ep][:episode]
        scored = score_stream_simple(item[:stream])
        next unless scored
        if !best_per_ep[key] || scored[:score] > best_per_ep[key][:score]
          best_per_ep[key] = scored
        end
      end
      if best_per_ep.empty?
        puts "#{streams.size} streams, no S01E01/S01E02 found"
        return nil
      end
      magnets = best_per_ep.sort.map do |ep_num, scored|
        puts "S01E#{ep_num}: #{scored[:res]}p, #{scored[:seeds]} seeds"
        build_magnet(scored[:hash], "#{title} S01E#{ep_num} (#{year})")
      end
      puts "#{magnets.size} episodes queued"
      magnets
    else
      best = pick_best_stream(streams)
      unless best
        puts "#{streams.size} streams, none in 480/720/1080p"
        return nil
      end
      puts "#{best[:res]}p, #{best[:seeds]} seeds"
      build_magnet(best[:hash], "#{title} (#{year})")
    end
  end

  # ---- end Torrentio/Cinemeta ----

  def run(argv = ARGV)
    vlc_open_recent
    promote_complete_from_staging
    text = argv.empty? ? "grab us a couple new movies" : argv.join(" ")
    request = parse_request(text)
    result = dispatch(request)
    exit(result[:ok] ? 0 : 1)
  end

  def vlc_open_recent
    return unless File.directory?(MAGNET_DIR)
    @vlc_opened ||= {}
    Dir.glob(File.join(MAGNET_DIR, "*.mkv")).each do |file|
      next unless File.file?(file)
      next if @vlc_opened[file]
      mtime = File.mtime(file)
      next if mtime < Time.now - 900
      @vlc_opened[file] = true
      pid = Process.spawn("open", "-a", "VLC", file,
                          [:out, :err] => File::NULL)
      Process.detach(pid)
      puts "mov0: opening #{File.basename(file)} with VLC"
    end
  end

  # ---------------- automatic core ----------------

  def parse_request(text)
    value = text.to_s.strip
    {
      count: count_from(value),
      title: title_from(value),
      year_exact: year_from(value),
      kind: kind_from(value),
      exact: value.match?(TITLE_QUOTE_RE),
      magnet_arg: value.match(MAGNET_RE)&.to_s,
    }
  end

  def kind_from(value)
    return :series if value.match?(SERIES_RE) && !value.match?(MOVIE_RE)
    :film
  end

  def count_from(value)
    return BUNCH if value.match?(/\b(?:bunch|heap|pile|lots?|many)\b/i)
    return FEW if value.match?(/\b(?:few|some|couple)\b/i)

    NUMBER_WORDS.find { |word, _| value.match?(/\b#{word}\b/i) }&.last ||
      (value.match(/\b(\d{1,2})\b/)&.captures&.first&.to_i) || FEW
  end

  def title_from(value)
    return value.match(TITLE_QUOTE_RE)&.captures&.first if value.match?(TITLE_QUOTE_RE)

    words = value.downcase.scan(/[a-z0-9']+/).reject do |word|
      STOPWORDS.include?(word) || word.match?(/\A\d{1,2}\z/)
    end
    words.join(" ")
  end

  def year_from(value)
    return nil if value.match?(TITLE_QUOTE_RE)
    value[RECENT_YEAR_RE, 1]&.to_i
  end

  def shelf_size(count)
    (count.to_i.clamp(1, 20) * 2).clamp(4, SHELF.size)
  end

  def shelf_score(entry, words, year_exact)
    hay = "#{entry[:title]} #{entry[:note]} #{entry[:tags].join(' ')}".downcase
    score = words.sum { |word| hay.include?(word) ? 1 : 0 }
    score += 2 if year_exact && entry[:year] == year_exact
    score
  end

  def search(request)
    pool = SHELF.select { |entry| entry[:kind] == request[:kind] }
    pool.reject! { |entry| seen?("#{entry[:title]} (#{entry[:year]})") }
    words = request[:title].to_s.downcase.split
    scored = pool.map { |entry| [entry, shelf_score(entry, words, request[:year_exact])] }
    matched, rest = scored.partition { |_entry, score| score.positive? }

    if matched.empty? && request[:exact] && words.any?
      return [
        { kind: :error, message: "\"#{request[:title]}\" is not on the recent shelf; " \
          "the shelf is post-2024 acclaimed titles only — add a magnet to ./mov-magnets next to mov.rb for anything else" }
      ]
    end

    (matched.sort_by { |_entry, score| -score }.map(&:first) + rest.map(&:first))
      .first(shelf_size(request[:count]))
  end

  def magnets_from_file
    return {} unless File.file?(MAGNETS_FILE)

    result = {}
    File.readlines(MAGNETS_FILE, chomp: true).each do |line|
      next if line.strip.empty? || line.start_with?("#")

      parts = line.split("|", 2)
      next unless parts.size == 2 && parts.last.match?(MAGNET_RE)

      result[parts.first.strip] = parts.last.strip
    end
    result
  end

  def seen_titles
    return Set.new unless File.file?(SEEN_FILE)

    Set.new(File.readlines(SEEN_FILE, chomp: true).map(&:strip).reject(&:empty?).map(&:downcase))
  end

  def mark_seen(title)
    File.open(SEEN_FILE, "a") { |f| f.puts title.to_s.downcase }
  end

  def seen?(title)
    seen_titles.include?(title.to_s.downcase)
  end

  def magnet_for(entry, request)
    return request[:magnet_arg] unless request[:magnet_arg].to_s.empty?

    file_magnet = magnets_from_file.find { |title, _magnet| entry[:title].downcase.include?(title.downcase) || title.downcase.include?(entry[:title].downcase) }
    return file_magnet.last if file_magnet

    MAGNETS[entry[:title].downcase]
  end

  def download_entry(entry, magnet = nil)
    title = "#{entry[:title]} (#{entry[:year]})"
    return if seen?(title)

    magnet ||= magnet_for(entry, {})
    magnet ||= torrentio_lookup(entry)

    if magnet.is_a?(Array)
      if magnet.empty?
        puts "mov0: #{title} — no magnet available"
        return
      end
      magnet.each { |m| download_magnet(m, title) }
      puts "mov0: #{title} — #{magnet.size} episode(s) queued → #{MAGNET_DIR}"
      mark_seen(title)
      return
    end

    unless magnet.to_s.empty?
      puts "mov0: #{title} — magnet queued → #{MAGNET_DIR}"
      download_magnet(magnet, title)
      mark_seen(title)
      return
    end

    puts "mov0: #{title} — no magnet available"
  end

  def download_magnet(magnet, label)
    return puts "mov0: disk full — stopping downloads" unless disk_space_ok?

    FileUtils.mkdir_p(STAGING_DIR)
    pid = Process.spawn("aria2c", "--quiet", "--summary-interval=0",
                        "-d", STAGING_DIR,
                        "--bt-metadata-only=false", magnet,
                        [:out, :err] => File::NULL)
    @aria_pids ||= []
    @aria_pids << pid
    Process.detach(pid)
  rescue Errno::ENOENT
    puts "mov0: aria2c not installed — install it to pull magnets"
  end

  def promote_complete_from_staging
    return unless File.directory?(STAGING_DIR)

    video_exts = %w[.mkv .mp4 .avi .mov]
    Dir.glob(File.join(STAGING_DIR, "**", "*")).each do |path|
      next unless File.file?(path)
      next unless video_exts.include?(File.extname(path).downcase)

      staging_subdir = File.dirname(path)
      aria2_stub = path + ".aria2"
      File.delete(aria2_stub) rescue nil

      dest = File.join(MAGNET_DIR, File.basename(path))
      begin
        FileUtils.mv(path, dest)
        puts "mov0: #{File.basename(dest)} — download complete → #{MAGNET_DIR}"
      rescue => e
        puts "mov0: failed to move #{File.basename(path)}: #{e.message}"
      end
    end

    # Clean up empty staging subdirectories and leftover .aria2 stubs
    Dir.glob(File.join(STAGING_DIR, "**", "*.aria2*")).each { |f| File.delete(f) rescue nil }
    Dir.glob(File.join(STAGING_DIR, "**", "*")).sort.reverse_each do |path|
      next unless File.directory?(path)
      begin
        Dir.rmdir(path) rescue nil
      rescue
        nil
      end
    end
  end

  def disk_space_ok?
    begin
      fs = `df -k "#{MAGNET_DIR}"`.lines.last.split
      free_kb = fs[3].to_i
      free_kb * 1024 >= DISK_FLOOR
    rescue
      true
    end
  end

  def stop_all_downloads
    @aria_pids ||= []
    @aria_pids.each do |pid|
      begin
        Process.kill("TERM", pid)
      rescue Errno::ESRCH, Errno::EPERM
        nil
      end
    end
    @aria_pids.clear
    puts "mov0: all downloads stopped"
  end

  def dispatch(request)
    # A direct magnet URI is downloaded on its own, bypassing the shelf.
    unless request[:magnet_arg].to_s.empty?
      download_magnet(request[:magnet_arg], "direct magnet")
      puts "mov0: direct magnet queued → #{MAGNET_DIR}"
      return { ok: true }
    end

    entries = search(request)
    return { ok: false, output: entries.first[:message] } if entries.is_a?(Array) && entries.first.is_a?(Hash) && entries.first[:kind] == :error

    result = download_queue(entries, request)
    { ok: result[:ok] }
  end

  def download_queue(entries, request)
    requested = request.fetch(:count, FEW).to_i.clamp(1, 20)
    queued = 0
    skipped = 0

    unless disk_space_ok?
      stop_all_downloads
      puts "mov0: disk below #{DISK_FLOOR / 1024 / 1024} MB — all downloads stopped"
      return { ok: false, queued: 0 }
    end

    entries.each do |entry|
      break if queued >= requested

      title = "#{entry[:title]} (#{entry[:year]})"
      next if seen?(title)

      magnet = magnet_for(entry, request)
      magnet ||= torrentio_lookup(entry)

      if magnet.is_a?(Array)
        if magnet.empty?
          puts "mov0: #{entry[:title]} (#{entry[:year]}) — no magnet available"
          skipped += 1
          next
        end
        magnet.each { |m| download_magnet(m, "#{entry[:title]} (#{entry[:year]})") }
        queued += magnet.size
        next
      end

      unless magnet.to_s.empty?
        download_entry(entry, magnet)
        queued += 1
        next
      end

      puts "mov0: #{entry[:title]} (#{entry[:year]}) — no magnet available"
      skipped += 1
    end

    puts "mov0: #{queued} queued#{skipped.zero? ? "" : ", #{skipped} skipped"} → #{MAGNET_DIR} (#{entries.size} shelf picks available)"
    { ok: queued >= requested, queued: queued }
  end
end

if __FILE__ == $PROGRAM_NAME
  Mov.run(ARGV)
end
