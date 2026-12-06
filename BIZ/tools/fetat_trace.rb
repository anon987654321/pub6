# frozen_string_literal: true

# Retrace fetat_image.jpg (beside this script) as vector SVG: outline the
# centerlines, stroke them at one uniform width, keep the ragged line.
#
# Binarize with ImageMagick into the machine's tmp, read the PBM (P4), thin
# the ink to its skeleton (Zhang-Suen), chain the skeleton into lines,
# simplify each with Ramer-Douglas-Peucker at a small epsilon (the ragged
# hand survives; only stair-steps go), and emit one group of paths stroked
# at the drawing's own dominant thickness.

require "open3"
require "tmpdir"

SRC_IMAGE = File.expand_path("fetat_image.jpg", __dir__)
OUT = File.expand_path("fetat.svg", __dir__)
EPSILON = 1.4
# The eight pixel neighbours, clockwise from east.
NEIGHBOURS = [[1, 0], [1, 1], [0, 1], [-1, 1], [-1, 0], [-1, -1], [0, -1], [1, -1]].freeze

LOGO_TMP = File.join(Dir.tmpdir, "fetat-logo")
PBM = File.join(LOGO_TMP, "image_bw.pbm")
Dir.mkdir(LOGO_TMP) unless File.directory?(LOGO_TMP)
unless File.file?(PBM)
  _out, err, status = Open3.capture3("magick", SRC_IMAGE, "-colorspace", "gray",
                                     "-threshold", "60%", "-resize", "624x416", PBM)
  raise "binarization failed: #{err.strip}" unless status.success?
end

def read_pbm(path)
  data = File.binread(path)
  raise "not P4" unless data.start_with?("P4\n")

  m = /\AP4\s+(\d+)\s+(\d+)\s/.match(data)
  w, h = m[1].to_i, m[2].to_i
  off = m.end(0)
  off += 1 if data[off] == "\n"
  row_bytes = (w + 7) / 8
  bits = data.byteslice(off, row_bytes * h)
  raise "short body (#{bits.bytesize} < #{row_bytes * h})" if bits.bytesize < row_bytes * h

  grid = Array.new(h) do |y|
    row = bits.byteslice(y * row_bytes, row_bytes).unpack("C*")
    Array.new(w) { |x| (row[x / 8] >> (7 - (x % 8))) & 1 }
  end
  [w, h, grid]
end

def each_ink(grid)
  grid.each_index do |y|
    grid[y].each_index { |x| yield x, y if grid[y][x] == 1 }
  end
end

def ink?(grid, x, y)
  (grid[y] && grid[y][x]) == 1
end

def neighbour_count(grid, x, y)
  NEIGHBOURS.count { |dx, dy| ink?(grid, x + dx, y + dy) }
end

# One Zhang-Suen sub-pass: mark the pixels it deletes, then clear them.
def thin_subpass!(grid, sub)
  height = grid.size
  width = grid[0].size
  marks = []
  each_ink(grid) do |x, y|
    ring = NEIGHBOURS.map { |dx, dy| grid[(y + dy) % height][(x + dx) % width] }
    transitions = 8.times.count { |i| ring[i].zero? && ring[(i + 1) % 8] == 1 }
    p2, p4, p6, p8 = ring[0], ring[2], ring[4], ring[6]
    next unless transitions == 1 && ring.sum.between?(2, 6)
    next unless (sub.zero? ? p2 * p4 * p6 : p2 * p4 * p8).zero?
    next unless (sub.zero? ? p4 * p6 * p8 : p2 * p6 * p8).zero?

    marks << [x, y]
  end
  marks.each { |x, y| grid[y][x] = 0 }
  !marks.empty?
end

def thin!(grid)
  pass = 0
  loop do
    pass += 1
    changed = false
    2.times { |sub| changed = true if thin_subpass!(grid, sub) }
    break unless changed
    break if pass > 30
  end
end

# Walk from a point while the way forks nowhere.
def walk(grid, start, visited)
  chain = [start]
  visited[start] = true
  loop do
    cx, cy = chain.last
    step = NEIGHBOURS.filter_map { |dx, dy| [cx + dx, cy + dy] }
                     .find { |px, py| ink?(grid, px, py) && !visited[[px, py]] }
    break unless step

    chain << step
    visited[step] = true
  end
  chain
end

# The deviation of the furthest point from the chord a..b.
def furthest(pts, a, b)
  ax, ay = pts[a]
  bx, by = pts[b]
  dx, dy = bx - ax, by - ay
  len = Math.sqrt(dx * dx + dy * dy)
  worst, wi = 0.0, nil
  ((a + 1)...b).each do |i|
    px, py = pts[i]
    d = len.zero? ? Math.sqrt((px - ax)**2 + (py - ay)**2)
                  : ((dy * (px - ax) - dx * (py - ay)).abs / len)
    worst, wi = d, i if d > worst
  end
  [worst, wi]
end

def rdp(pts, epsilon)
  return pts if pts.length < 3

  keep = Array.new(pts.length, false)
  keep[0] = keep[-1] = true
  stack = [[0, pts.length - 1]]
  until stack.empty?
    a, b = stack.pop
    next if b <= a + 1

    worst, wi = furthest(pts, a, b)
    next unless worst > epsilon

    keep[wi] = true
    stack << [a, wi] << [wi, b]
  end
  pts.each_index.select { |i| keep[i] }.map { |i| pts[i] }
end

# Chamfer distance to the nearest white, forward then backward.
def chamfer!(dt)
  height = dt.size
  width = dt[0].size
  [[(0...height), (0...width), -1, -1], [(height - 1).downto(0), (width - 1).downto(0), 1, 1]].each do |rows, cols, dy, dx|
    rows.each do |y|
      cols.each do |x|
        current = dt[y][x]
        next if current.zero?

        vertical = y + dy
        horizontal = x + dx
        down = vertical.between?(0, height - 1) ? dt[vertical][x] + 1 : 999
        across = horizontal.between?(0, width - 1) ? dt[y][horizontal] + 1 : 999
        dt[y][x] = [current, down, across].min
      end
    end
  end
end

_width, _height, G = read_pbm(PBM)

sk = G.map(&:dup)
thin!(sk)
skeleton = []
each_ink(sk) { |x, y| skeleton << [x, y] }
abort "empty skeleton" if skeleton.empty?

# From each endpoint, then close whatever circuits remain.
visited = Hash.new(false)
chains = []
skeleton.each do |point|
  next if visited[point] || neighbour_count(sk, *point) != 1

  chains << walk(sk, point, visited)
end
skeleton.each do |point|
  next if visited[point] || neighbour_count(sk, *point) > 2

  chain = walk(sk, point, visited)
  chains << chain if chain.length > 1
end

# Drop specks, keep everything a reader can see.
chains.reject! { |chain| chain.length < 6 }
simplified = chains.map { |chain| rdp(chain, EPSILON) }

# One width: the ink's own dominant half-thickness, doubled.
dt = G.map(&:dup)
chamfer!(dt)
samples = skeleton.map { |x, y| dt[y][x] }.sort
width = [(samples[samples.length * 19 / 20] || 3) * 2 - 1, 3].max

points = simplified.flatten(1)
min_x, max_x = points.map(&:first).minmax
min_y, max_y = points.map(&:last).minmax
pad = width * 2

paths = simplified.map do |line|
  line.each_with_index.map { |(x, y), i| "#{i.zero? ? 'M' : 'L'}#{x} #{y}" }.join
end
svg = <<~SVG
  <?xml version="1.0" encoding="UTF-8"?>
  <svg xmlns="http://www.w3.org/2000/svg" viewBox="#{min_x - pad} #{min_y - pad} #{max_x - min_x + pad * 2} #{max_y - min_y + pad * 2}" role="img" aria-label="FETAT">
    <title>FETAT</title>
    <g fill="none" stroke="currentColor" stroke-width="#{width}" stroke-linecap="round" stroke-linejoin="round">
      #{paths.map { |d| %(<path d="#{d}"/>) }.join("\n      ")}
    </g>
  </svg>
SVG

File.write(OUT, svg)
puts "skeleton pts=#{skeleton.length} chains=#{chains.length} width=#{width} -> #{OUT}"
