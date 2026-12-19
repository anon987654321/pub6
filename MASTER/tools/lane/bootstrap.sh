#!/bin/bash
# Rebuild the off-host receipt lane on a bare host: user-space Ruby, the
# missing dev/runtime packages, bundler. The recipe is the one the 2026-12-18
# landing session improvised and the 2026-12-19 rebuild re-ran end to end;
# the traps it encodes are recorded in RAILS/test/off_host_lane.md.
#
#   MASTER/tools/lane/bootstrap.sh [lane-dir]
#
# Lane defaults to ~/pub6-lane. Everything installs inside that directory —
# nothing touches system paths, nothing needs root beyond apt-get download.
set -euo pipefail
LANE="${1:-$HOME/pub6-lane}"
mkdir -p "$LANE/pkgs" "$LANE/src"

# 1. The packages Debian does not install on a bare lane host, extracted
#    user-space. libyaml-dev is the Ruby build's one hard dev requirement;
#    libvips and its transitive debs are what the app suites and STUDIO need;
#    zsh is what test_tool_gates shells out to.
cd "$LANE/pkgs"
for p in libyaml-dev libvips42t64 libcgif0 libmatio13 libspng0 zsh; do
  if ! ls "${p}"_*.deb >/dev/null 2>&1; then apt-get download "$p"; fi
done
for d in *.deb; do dpkg-deb -x "$d" "$LANE/pkgs/root"; done
# The extracted zsh goes on PATH for every later receipt run of this lane;
# receipt.sh and env_check.sh add the same two directories.
export PATH="$LANE/pkgs/root/bin:$LANE/pkgs/root/usr/bin:$PATH"

# 2. Ruby, built against the extracted yaml headers and the system dev pair
#    (zlib1g-dev, libssl-dev, libffi-dev must already be present — the
#    zlib runtime twin trap is mixing an extracted header with a different
#    system runtime). The build takes a few minutes on two cores.
cd "$LANE/src"
RUBY=3.4.13
if [ ! -d "ruby-$RUBY" ]; then
  curl -sSLO "https://cache.ruby-lang.org/pub/ruby/3.4/ruby-$RUBY.tar.gz"
  tar xzf "ruby-$RUBY.tar.gz"
fi
cd "ruby-$RUBY"
if [ ! -f "$LANE/ruby/bin/ruby" ]; then
  CPPFLAGS="-I$LANE/pkgs/root/usr/include" \
  LDFLAGS="-L$LANE/pkgs/root/usr/lib/x86_64-linux-gnu -Wl,-rpath,$LANE/pkgs/root/usr/lib/x86_64-linux-gnu" \
    ./configure --prefix="$LANE/ruby" --disable-install-doc
  make -j2
  make install
fi
"$LANE/ruby/bin/ruby" -v
"$LANE/ruby/bin/gem" install bundler --no-document

# 3. Sanity: the four extensions the suites cannot start without.
"$LANE/ruby/bin/ruby" -rzlib -ryaml -ropenssl -rfiddle -e 'puts "core-ok #{RUBY_VERSION}"'
echo "LANE BOOTSTRAP DONE: $LANE"
