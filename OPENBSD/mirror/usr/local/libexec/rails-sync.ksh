#!/bin/ksh
# App-owned staged Rails tree synchronizer. It never runs as root and never
# accepts an arbitrary source or destination path from its caller.
set -e
set -o pipefail
PATH=/usr/local/bin:/usr/bin:/bin
export PATH
unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_CONFIG_COUNT GIT_CONFIG_PARAMETERS
unset TAR_OPTIONS RUBYOPT RUBYLIB GEM_HOME GEM_PATH BUNDLE_GEMFILE BUNDLE_PATH BUNDLE_BIN_PATH

[ "$#" -eq 2 ] || { echo "rails-sync: expected app and fixed mode" >&2; exit 64; }
app=$1
mode=$2
case "$app" in
  brgen|amber|bsdports) ;;
  *) echo "rails-sync: refused unknown app: $app" >&2; exit 64 ;;
esac
case "$mode" in
  app|shared) ;;
  *) echo "rails-sync: refused unknown mode: $mode" >&2; exit 64 ;;
esac
[ "$(id -un)" = "$app" ] || { echo "rails-sync: must run as the selected app user" >&2; exit 77; }

repo=/home/dev/pub5
rails_root=/home/dev/pub5/RAILS
app_uid=$(id -u)
app_home=/home/$app
app_dir=$app_home/app
[ ! -L /home/dev ] && [ -d /home/dev ] || { echo "rails-sync: /home/dev is not a real directory" >&2; exit 1; }
[ ! -L "$repo" ] && [ -d "$repo" ] || { echo "rails-sync: checkout is missing or symlinked" >&2; exit 1; }
[ ! -L "$rails_root" ] && [ -d "$rails_root" ] || { echo "rails-sync: Rails source root is missing or symlinked" >&2; exit 1; }
[ ! -L "$app_home" ] && [ -d "$app_home" ] && [ "$(stat -f %u "$app_home")" = "$app_uid" ] || {
  echo "rails-sync: app home must be a real app-owned directory" >&2
  exit 1
}
[ ! -L "$app_dir" ] && [ -d "$app_dir" ] && [ "$(stat -f %u "$app_dir")" = "$app_uid" ] || {
  echo "rails-sync: app tree must be a real app-owned directory" >&2
  exit 1
}

drop_staging() {
  # NEVER_BATCH_DELETE: remove one of this script's own staging roots by
  # name, never by glob. ROOT must equal PREFIX or live under it, PREFIX
  # must be a staging root this script created (.$base.sync.$$,
  # .$base.previous.$$, .archive.$$); symlinks and foreign-owned trees are
  # refused, not deleted.
  typeset root prefix name owner
  root=$1
  prefix=$2
  name=${prefix##*/}
  case $name in
  .*.sync.*|.*.previous.*|.archive.*) ;;
  *) echo "rails-sync: refused non-staging root: $prefix" >&2; return 1 ;;
  esac
  case $root in
  "$prefix"|"$prefix"/*) ;;
  *) echo "rails-sync: refused path outside the staging root: $root" >&2; return 1 ;;
  esac
  [ -e "$root" ] || return 0
  [ ! -L "$root" ] || { echo "rails-sync: refusing to remove a symlink: $root" >&2; return 1; }
  owner=$(stat -f %u "$root") || return 1
  [ "$owner" = "$app_uid" ] || { echo "rails-sync: refusing to remove a foreign tree: $root" >&2; return 1; }
  rm -r -f "$root"
}

archive_tracked_tree() {
  # Every variable here must be typeset: in ksh a plain assignment inside a
  # function is GLOBAL, and target/source_dir are also the caller's names in
  # sync_tree_stage. Measured on vm23 2026-11-08 (deploy r5, trace on pid
  # 55275): the raw assignment set target to the stage path, the caller's
  # [ -e "$target" ] then answered true, and the sync moved its own stage
  # into previous - so the preserve mv failed on a vanished staging path
  # while /home/brgen/app was never renamed at all. Four deploys refused on
  # this one line.
  typeset source_dir target source_rel archive_root tree entry
  source_dir=$1
  target=$2
  source_rel=${source_dir#"$rails_root"/}
  case "$source_rel" in
    "$app"|__shared) ;;
    *) echo "rails-sync: refused source tree: $source_rel" >&2; return 1 ;;
  esac
  archive_root=$target/.archive.$$
  [ ! -e "$archive_root" ] && [ ! -L "$archive_root" ] || {
    echo "rails-sync: refusing stale archive path: $archive_root" >&2
    return 1
  }
  mkdir "$archive_root"
  if ! git -c safe.directory="$repo" -C "$repo" archive HEAD "RAILS/$source_rel" | tar xf - -C "$archive_root"; then
    drop_staging "$archive_root" "$archive_root"
    echo "rails-sync: Git archive failed for RAILS/$source_rel" >&2
    return 1
  fi
  tree=$archive_root/RAILS/$source_rel
  [ -d "$tree" ] && [ ! -L "$tree" ] || {
    drop_staging "$archive_root" "$archive_root"
    echo "rails-sync: tracked source tree is missing: RAILS/$source_rel" >&2
    return 1
  }
  for entry in "$tree"/* "$tree"/.[!.]*; do
    [ -e "$entry" ] || [ -L "$entry" ] || continue
    mv "$entry" "$target/" || {
      drop_staging "$archive_root" "$archive_root"
      echo "rails-sync: could not stage tracked entry: $entry" >&2
      return 1
    }
  done
  drop_staging "$archive_root" "$archive_root"
}
sync_tree_stage() {
  # typeset for the same reason as archive_tracked_tree: the verticals mode
  # calls this function repeatedly inside one process, so the arguments it
  # re-assigns must not leak between iterations.
  typeset source_dir target preserve_state parent base stage previous \
    target_existed storage_carried log_carried assets_carried state state_path
  source_dir=$1
  target=$2
  preserve_state=$3
  [ ! -L "$source_dir" ] && [ -d "$source_dir" ] || {
    echo "rails-sync: source is missing or symlinked: $source_dir" >&2
    return 1
  }

  parent=$(dirname "$target")
  base=$(basename "$target")
  stage=$parent/.$base.sync.$$
  previous=$parent/.$base.previous.$$
  if [ -e "$stage" ] || [ -L "$stage" ] || [ -e "$previous" ] || [ -L "$previous" ]; then
    echo "rails-sync: refusing stale staging path for $target" >&2
    return 1
  fi

  if [ -e "$target" ] || [ -L "$target" ]; then
    [ ! -L "$target" ] && [ -d "$target" ] && [ "$(stat -f %u "$target")" = "$app_uid" ] || {
      echo "rails-sync: destination must be a real app-owned directory: $target" >&2
      return 1
    }
  fi

  if [ "$preserve_state" = yes ] && [ -d "$target" ]; then
    for state in storage log; do
      state_path=$target/$state
      if [ -e "$state_path" ] || [ -L "$state_path" ]; then
        [ ! -L "$state_path" ] && [ -d "$state_path" ] &&
          [ "$(stat -f %u "$state_path")" = "$app_uid" ] || {
            echo "rails-sync: runtime state must be a real app-owned directory: $state_path" >&2
            return 1
          }
      fi
    done
    if [ -e "$target/public" ] || [ -L "$target/public" ]; then
      [ ! -L "$target/public" ] && [ -d "$target/public" ] &&
        [ "$(stat -f %u "$target/public")" = "$app_uid" ] || {
          echo "rails-sync: public path must be a real app-owned directory" >&2
          return 1
        }
      if [ -e "$target/public/assets" ] || [ -L "$target/public/assets" ]; then
        [ ! -L "$target/public/assets" ] && [ -d "$target/public/assets" ] &&
          [ "$(stat -f %u "$target/public/assets")" = "$app_uid" ] || {
            echo "rails-sync: generated assets must be a real app-owned directory" >&2
            return 1
          }
      fi
    fi
  fi

  mkdir "$stage"
  if ! archive_tracked_tree "$source_dir" "$stage"; then
    drop_staging "$stage" "$stage"
    echo "rails-sync: source archive failed; destination left untouched" >&2
    return 1
  fi
  find "$stage" -name '._*' -type f -exec rm -f {} \;

  target_existed=0
  storage_carried=0
  log_carried=0
  assets_carried=0
  if [ -e "$target" ]; then
    mv "$target" "$previous" || { drop_staging "$stage" "$stage"; return 1; }
    target_existed=1
  fi

  if [ "$preserve_state" = yes ] && [ "$target_existed" -eq 1 ]; then
    for state in storage log; do
      if [ -d "$previous/$state" ]; then
        if [ -e "$stage/$state" ] || [ -L "$stage/$state" ]; then
          drop_staging "$stage/$state" "$stage" || {
            [ -d "$previous" ] && mv "$previous" "$target"
            drop_staging "$stage" "$stage"
            return 1
          }
        fi
        if ! mv "$previous/$state" "$stage/$state"; then
          [ "$storage_carried" -eq 1 ] && mv "$stage/storage" "$previous/storage"
          [ "$log_carried" -eq 1 ] && mv "$stage/log" "$previous/log"
          mv "$previous" "$target"
          drop_staging "$stage" "$stage"
          echo "rails-sync: could not preserve runtime state: $state" >&2
          return 1
        fi
        if [ "$state" = storage ]; then storage_carried=1; fi
        if [ "$state" = log ]; then log_carried=1; fi
      fi
    done

    if [ -d "$previous/public/assets" ]; then
      if [ -L "$stage/public" ]; then
        [ "$storage_carried" -eq 1 ] && mv "$stage/storage" "$previous/storage"
        [ "$log_carried" -eq 1 ] && mv "$stage/log" "$previous/log"
        mv "$previous" "$target"
        drop_staging "$stage" "$stage"
        echo "rails-sync: staged public path is a symlink" >&2
        return 1
      fi
      [ -d "$stage/public" ] || mkdir -p "$stage/public"
      if [ -e "$stage/public/assets" ] || [ -L "$stage/public/assets" ]; then
        drop_staging "$stage/public/assets" "$stage" || {
          [ "$storage_carried" -eq 1 ] && mv "$stage/storage" "$previous/storage"
          [ "$log_carried" -eq 1 ] && mv "$stage/log" "$previous/log"
          mv "$previous" "$target"
          drop_staging "$stage" "$stage"
          return 1
        }
      fi
      if ! mv "$previous/public/assets" "$stage/public/assets"; then
        [ "$storage_carried" -eq 1 ] && mv "$stage/storage" "$previous/storage"
        [ "$log_carried" -eq 1 ] && mv "$stage/log" "$previous/log"
        mv "$previous" "$target"
        drop_staging "$stage" "$stage"
        echo "rails-sync: could not preserve compiled assets" >&2
        return 1
      fi
      assets_carried=1
    fi
  fi

  if ! mv "$stage" "$target"; then
    if [ "$assets_carried" -eq 1 ]; then
      mkdir -p "$previous/public"
      mv "$stage/public/assets" "$previous/public/assets"
    fi
    [ "$storage_carried" -eq 1 ] && mv "$stage/storage" "$previous/storage"
    [ "$log_carried" -eq 1 ] && mv "$stage/log" "$previous/log"
    [ "$target_existed" -eq 1 ] && mv "$previous" "$target"
    drop_staging "$stage" "$stage"
    echo "rails-sync: activation failed; previous tree restored" >&2
    return 1
  fi

  [ "$target_existed" -eq 0 ] || drop_staging "$previous" "$previous"
  echo "rails-sync: activated $target"
}

# __shared reads the fleet inventory from its parent directory, as RAILS/__shared
# reads RAILS/apps.yml. Without it Shared::MobileAppRegistry raised on every
# /.well-known/assetlinks.json and apple-app-site-association request: brgen's
# canary saw both answer 500 after the 2026-11-26 deploy.
sync_inventory() {
  typeset source target stage
  source=$rails_root/apps.yml
  target=$app_home/apps.yml
  stage=$app_home/.apps.yml.sync.$$
  [[ ! -L $source && -f $source ]] || { echo "rails-sync: inventory is missing or symlinked" >&2; return 1; }
  [[ ! -L $target && ! -e $stage ]] || {
    echo "rails-sync: refusing symlinked or stale inventory path" >&2
    return 1
  }
  cp "$source" "$stage"
  chmod 0644 "$stage"
  mv -f "$stage" "$target"
  echo "rails-sync: installed $target"
}

case "$mode" in
  app)
    sync_tree_stage "$rails_root/$app" "$app_dir" yes
    ;;
  shared)
    sync_tree_stage "$rails_root/__shared" "$app_home/__shared" no
    sync_inventory
    ;;
esac
