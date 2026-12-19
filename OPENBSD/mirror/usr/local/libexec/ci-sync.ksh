#!/bin/ksh
# Root-owned code, deliberately executed with the selected app's UID and groups.
# All file mutation is app-scoped; this script must never run as root.
set -e
set -o pipefail
PATH=/usr/local/bin:/usr/bin:/bin
export PATH
GIT_CONFIG_NOSYSTEM=1
GIT_CONFIG_GLOBAL=/dev/null
export GIT_CONFIG_NOSYSTEM GIT_CONFIG_GLOBAL
unset GIT_CONFIG_SYSTEM
unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_CONFIG_COUNT GIT_CONFIG_PARAMETERS
unset TAR_OPTIONS RUBYOPT RUBYLIB GEM_HOME GEM_PATH

# NEVER_BATCH_DELETE: remove one named tree after inspection. The argument is
# a literal destination path this script maintains - no globs, no wildcards.
# A symlink, a non-directory or a foreign-owned tree is refused, not deleted.
drop_tree() {
  typeset root owner
  root=$1
  [ -e "$root" ] || return 0
  [ ! -L "$root" ] || { echo "ci-sync: refusing to remove a symlink: $root" >&2; exit 1; }
  [ -d "$root" ] || { echo "ci-sync: refusing to remove a non-directory: $root" >&2; exit 1; }
  owner=$(stat -f %u "$root")
  [ "$owner" = "$uid" ] || { echo "ci-sync: refusing to remove a foreign tree: $root" >&2; exit 1; }
  rm -r -f "$root"
}

[ "$#" -eq 1 ] || { echo "ci-sync: expected one app name" >&2; exit 64; }
app=$1
case "$app" in
  brgen|amber|bsdports) ;;
  *) echo "ci-sync: refused unknown app: $app" >&2; exit 64 ;;
esac
[ "$(id -un)" = "$app" ] || { echo "ci-sync: must run as the selected app user" >&2; exit 77; }

# su -m carries the caller's environment: a root-invoked sync arrives with
# HOME=/root, and git then probes /root/.config/git for its default excludes
# file on every command (permission-denied warnings on every sync step,
# 2026-11-25). GIT_CONFIG_GLOBAL=/dev/null below replaces the config file but
# not the excludes-file default, so HOME itself must belong to the app.
app_home=/home/$app
export HOME="$app_home"

repo=/home/dev/pub5
src=$repo/RAILS/$app
app_dir=$app_home/app
mirror=$app_home/pub4-rails
shared_src=$repo/RAILS/__shared
shared_dir=$app_home/__shared
uid=$(id -u)

[ -d "$repo/.git" ] && [ ! -L "$repo" ] || { echo "ci-sync: checkout is missing or a symlink" >&2; exit 1; }
[ -d "$src" ] && [ ! -L "$src" ] || { echo "ci-sync: Rails source tree is missing or a symlink" >&2; exit 1; }
[ -d "$app_home" ] && [ ! -L "$app_home" ] || { echo "ci-sync: app home is missing or a symlink" >&2; exit 1; }
[ -d "$app_dir" ] && [ ! -L "$app_dir" ] || { echo "ci-sync: app directory is missing or a symlink" >&2; exit 1; }
[ "$(stat -f %u "$app_home")" = "$uid" ] && [ "$(stat -f %u "$app_dir")" = "$uid" ] || {
  echo "ci-sync: app home and destination must be owned by $app" >&2
  exit 1
}

mkdir -p "$mirror"
[ ! -L "$mirror" ] && [ "$(stat -f %u "$mirror")" = "$uid" ] || {
  echo "ci-sync: mirror must be a real directory owned by $app" >&2
  exit 1
}
if [ -e "$mirror/MASTER" ] || [ -L "$mirror/MASTER" ]; then
  [ -d "$mirror/MASTER" ] && [ ! -L "$mirror/MASTER" ] &&
    [ "$(stat -f %u "$mirror/MASTER")" = "$uid" ] || {
      echo "ci-sync: MASTER mirror root must be a real app-owned directory" >&2
      exit 1
    }
else
  mkdir "$mirror/MASTER"
fi

# The CI mirror contains the exact tracked tree, not ignored local bundles.
drop_tree "$mirror/RAILS"
git -c safe.directory="$repo" -C "$repo" archive HEAD RAILS | tar xf - -C "$mirror"
if git -c safe.directory="$repo" -C "$repo" cat-file -e HEAD:MASTER/tools 2>/dev/null; then
  drop_tree "$mirror/MASTER/tools"
  git -c safe.directory="$repo" -C "$repo" archive HEAD MASTER/tools | tar xf - -C "$mirror"
fi
for subdir in data lib; do
  destination="$mirror/MASTER/$subdir"
  if [ -L "$destination" ]; then
    echo "ci-sync: refusing mirror directory symlink: $destination" >&2
    exit 1
  fi
  mkdir -p "$destination"
  [ "$(stat -f %u "$destination")" = "$uid" ] || {
    echo "ci-sync: mirror directory is not app-owned: $destination" >&2
    exit 1
  }
done
rm -f "$mirror/MASTER/data/tokens.yml"
git -c safe.directory="$repo" -C "$repo" archive HEAD MASTER/data/tokens.yml | tar xf - -C "$mirror"
# Justified growth: mirror must match the tracked tree, so laws.yml is restored
# symmetrically with tokens.yml when tracked. Without it, a tracked laws.yml
# vanishes from every mirror on each sync (PRESERVE_FIRST).
if git -c safe.directory="$repo" -C "$repo" cat-file -e HEAD:MASTER/data/laws.yml 2>/dev/null; then
  rm -f "$mirror/MASTER/data/laws.yml"
  git -c safe.directory="$repo" -C "$repo" archive HEAD MASTER/data/laws.yml | tar xf - -C "$mirror"
fi
drop_tree "$mirror/MASTER/lib/operator"
git -c safe.directory="$repo" -C "$repo" archive HEAD MASTER/lib/operator | tar xf - -C "$mirror"
# The Brgen surface inventory is included by the MASTER/tools archive above.
for rel in MASTER/lib/master/log.rb MASTER/lib/master/process_runner.rb \
           MASTER/lib/master/production_host.rb; do
  git -c safe.directory="$repo" -C "$repo" archive HEAD "$rel" | tar xf - -C "$mirror"
done

# Remove each mirrored directory before re-extraction so deleted files cannot
# survive forever. Preserve generated public/assets across the public/ refresh.
for dir_rel in test app lib config bin db engines public vendor/javascript; do
  [ -d "$src/$dir_rel" ] || continue
  if [ "$dir_rel" = public ] && [ -L "$app_dir/public" ]; then
    echo "ci-sync: refusing public directory symlink" >&2
    exit 1
  fi
  if [ "$dir_rel" = public ] && [ -d "$app_dir/public/assets" ]; then
    [ ! -L "$app_dir/public/assets" ] || {
      echo "ci-sync: refusing public/assets symlink" >&2
      exit 1
    }
    drop_tree "$app_dir/.assets-carry"
    mv "$app_dir/public/assets" "$app_dir/.assets-carry"
    drop_tree "$app_dir/public"
    mkdir -p "$app_dir/public"
    mv "$app_dir/.assets-carry" "$app_dir/public/assets"
    continue
  fi
  drop_tree "$app_dir/$dir_rel"
done
[ -d "$src/engines" ] || drop_tree "$app_dir/engines"

for rel in test app lib config bin db engines public vendor/javascript; do
  [ -e "$src/$rel" ] || continue
  tar cf - -C "$src" "$rel" | tar xf - -C "$app_dir"
done
for rel in Gemfile Gemfile.lock config.ru Rakefile .rubocop.yml .ruby-version; do
  [ -f "$src/$rel" ] || continue
  rm -f "$app_dir/$rel"
  tar cf - -C "$src" "$rel" | tar xf - -C "$app_dir"
done
for file in "$src"/*.sh; do
  [ -f "$file" ] || continue
  name=$(basename "$file")
  rm -f "$app_dir/$name"
  tar cf - -C "$src" "$name" | tar xf - -C "$app_dir"
done

[ -d "$shared_src" ] && [ ! -L "$shared_src" ] || {
  echo "ci-sync: shared source tree is missing or a symlink" >&2
  exit 1
}
if [ -e "$shared_dir" ] || [ -L "$shared_dir" ]; then
  [ -d "$shared_dir" ] && [ ! -L "$shared_dir" ] &&
    [ "$(stat -f %u "$shared_dir")" = "$uid" ] || {
      echo "ci-sync: shared destination must be a real app-owned directory" >&2
      exit 1
    }
  drop_tree "$shared_dir"
fi
mkdir -p "$shared_dir"
tar cf - -C "$shared_src" . | tar xf - -C "$shared_dir"

# Each app's .rubocop.yml inherits ../.rubocop.yml: RAILS/.rubocop.yml in the repo, the app home here.
if [[ -f "$repo/RAILS/.rubocop.yml" && ! -L "$repo/RAILS/.rubocop.yml" ]]; then
  rm -f "$app_home/.rubocop.yml"
  tar cf - -C "$repo/RAILS" .rubocop.yml | tar xf - -C "$app_home"
fi

# brgen's vertical engines are path gems inside its own tree now (engines/),
# so the app-tree copy above carries them; only the engine_roots pin below is
# brgen-specific.
if [ "$app" = brgen ]; then
  # test/importmap_engine_pins_test.rb requires ../../test/engine_roots: RAILS/test in the repo.
  if [[ -f "$repo/RAILS/test/engine_roots.rb" && ! -L "$repo/RAILS/test/engine_roots.rb" ]]; then
    mkdir -p "$app_home/test"
    rm -f "$app_home/test/engine_roots.rb"
    tar cf - -C "$repo/RAILS/test" engine_roots.rb | tar xf - -C "$app_home/test"
  fi
fi

echo "ci-sync: refreshed tracked CI mirror and $app copy-tree as $app"
