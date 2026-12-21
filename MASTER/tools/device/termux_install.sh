#!/usr/bin/env sh
# Provision MASTER natively inside Termux: system packages, the HTML parser,
# and a truthful boot receipt. POSIX sh: this runs before the guest Ruby exists.
#
# The runtime never installs packages (Mobile owns a foreground launcher, not
# a package manager), so this script is the only sanctioned device installer.
# Everything it installs is optional at runtime: without nokogiri the CLI
# still boots, and browse/probe refuse with named skips instead of crashes.
set -eu

REPO="https://github.com/anon987654321/pub6.git"
PACKAGES="git ruby clang make pkg-config libxml2 zlib openssl libffi readline"

fail() { printf 'termux-install0: %s\n' "$*" >&2; exit 1; }
say() { printf 'termux-install0: %s\n' "$*"; }

command -v pkg >/dev/null 2>&1 || fail "run this inside Termux, not Android's shell."
case "${PREFIX:-}" in
  /data/data/com.termux/files/usr|/data/user/0/com.termux/files/usr) ;;
  *) fail "unexpected Termux PREFIX; refusing to install." ;;
esac
[ "$(id -u)" != "0" ] || fail "refusing to install as root; run as the Termux user."

ROOT="${MASTER_INSTALL_DIR:-$HOME/pub6}"
case "$ROOT" in "$HOME"/*) ;; *) fail "install path must be below Termux HOME." ;; esac
[ ! -L "$ROOT" ] || fail "install path must not be a symbolic link."

if [ -d "$ROOT/.git" ]; then
  actual_origin="$(git -C "$ROOT" remote get-url origin 2>/dev/null || true)"
  [ "$actual_origin" = "$REPO" ] ||
    fail "existing checkout origin does not match canonical pub6; found ${actual_origin:-<none>}."
else
  [ ! -e "$ROOT" ] || fail "$ROOT exists but is not a Git checkout; move it aside and retry."
  if ! command -v git >/dev/null 2>&1; then
    pkg update -y
    pkg install -y git
  fi
  git clone --depth 1 --branch main "$REPO" "$ROOT"
fi

say "installing system packages: $PACKAGES"
pkg update -y
pkg install -y $PACKAGES || fail "a required package failed to install; check the Termux mirrors and retry."

if gem list -e nokogiri >/dev/null 2>&1 && gem list -e nokogiri | grep -q nokogiri; then
  say "nokogiri gem already present"
else
  say "building the nokogiri gem against system libraries (this compiles for a few minutes)"
  NOKOGIRI_USE_SYSTEM_LIBRARIES=1 gem install nokogiri -N --use-system-libraries ||
    fail "nokogiri failed to build; keep the terminal output and retry after freeing space."
fi

probe="$(ruby -rnokogiri -e 'print Nokogiri::HTML5.parse("<p>probe</p>").css("p").empty? ? "BROKEN" : "READY"' 2>/dev/null || echo ABSENT)"
case "$probe" in
  READY) say "parser ready: CSS selectors translate" ;;
  BROKEN) fail "parser binding is broken (libxml2 mismatch); reinstall libxml2 and nokogiri together." ;;
  *) fail "nokogiri does not load; keep the terminal output and retry." ;;
esac

if command -v vips >/dev/null 2>&1 || pkg install -y libvips >/dev/null 2>&1; then
  say "image stack: $(vips --version 2>/dev/null || echo 'unavailable; photo-review will refuse')"
else
  say "image stack unavailable; photo-review refuses with a named skip until libvips installs"
fi

if command -v termux-tts-speak >/dev/null 2>&1 || pkg install -y termux-api >/dev/null 2>&1; then
  say "speech: termux-tts-speak found; opt in inside a session with /tts"
else
  say "speech unavailable; install the Termux:API app and the termux-api package for /tts"
fi

if [ "${MASTER_MOBILE_AUTO_OLLAMA:-0}" = "1" ]; then
  if command -v ollama >/dev/null 2>&1 || pkg install -y ollama >/dev/null 2>&1; then
    say "local inference: ollama present; MASTER_AUTO_INSTALL_MODELS=1 lets the CLI pull a local lead"
  else
    say "local inference: ollama package unavailable; public compute still answers text"
  fi
else
  say "local inference skipped (about 0.6 GB); set MASTER_MOBILE_AUTO_OLLAMA=1 to install ollama"
fi

say "verifying the boot receipt"
if (cd "$ROOT/MASTER" && bin/master status >/dev/null 2>&1); then
  say "bin/master boots and status answers"
else
  say "WARNING: bin/master did not answer status; run bin/master in $ROOT/MASTER and read the first error"
fi

say "next: bin/master talks; 'master web' serves the phone browser face (iOS too);"
say "next: bin/master mobile --install-widget adds the Termux:Widget foreground shortcut"
say "done; nothing runs in the background and nothing was installed outside Termux HOME"
