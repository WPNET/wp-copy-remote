#!/usr/bin/env bash
set -e

repo_root=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
test_dir=$(mktemp -d)
trap 'rm -rf "$test_dir"' EXIT

print_success() { :; }

for script in "$repo_root/wp-pull-remote.sh" "$repo_root/wp-push-remote.sh"; do
    fixture="$test_dir/$(basename "$script")"
    source_dir="$fixture/source"
    destination_dir="$fixture/destination"
    log_target="$fixture/logs/debug.log"
    mkdir -p "$source_dir/wp-content" "$destination_dir/wp-content" "$fixture/logs"
    printf 'destination log\n' > "$log_target"
    ln -s "$log_target" "$destination_dir/wp-content/debug.log"
    printf 'transferred\n' > "$source_dir/ordinary.txt"
    touch "$destination_dir/obsolete.txt"
    mkdir -p "$source_dir/nested/wp-content"
    printf 'nested log\n' > "$source_dir/nested/wp-content/debug.log"

    eval "$(sed -n '/^excludes=(/p' "$script")"
    rsync_excludes=()
    for exclude in "${excludes[@]}"; do
        rsync_excludes+=("--exclude=$exclude")
    done
    sync_files() {
        rsync -a --delete "${rsync_excludes[@]}" "$source_dir/" "$destination_dir/"
    }
    assert_symlink_preserved() {
        [[ -L "$destination_dir/wp-content/debug.log" ]]
        [[ $(readlink "$destination_dir/wp-content/debug.log") == "$log_target" ]]
        [[ $(cat "$log_target") == 'destination log' ]]
    }

    # A missing source log must not delete the destination symlink.
    sync_files
    assert_symlink_preserved
    cmp "$source_dir/ordinary.txt" "$destination_dir/ordinary.txt"
    [[ ! -e "$destination_dir/obsolete.txt" ]]
    cmp "$source_dir/nested/wp-content/debug.log" "$destination_dir/nested/wp-content/debug.log"

    # A source log must not replace the symlink or change its target.
    printf 'source log\n' > "$source_dir/wp-content/debug.log"
    sync_files
    assert_symlink_preserved

    rm "$destination_dir/wp-content/debug.log"
    printf 'existing regular log\n' > "$destination_dir/wp-content/debug.log"
    sync_files
    [[ ! -L "$destination_dir/wp-content/debug.log" ]]
    [[ $(cat "$destination_dir/wp-content/debug.log") == 'existing regular log' ]]
    rm "$source_dir/wp-content/debug.log"
    sync_files
    [[ $(cat "$destination_dir/wp-content/debug.log") == 'existing regular log' ]]

    rm "$destination_dir/wp-content/debug.log"
    printf 'source log\n' > "$source_dir/wp-content/debug.log"
    sync_files
    [[ ! -e "$destination_dir/wp-content/debug.log" && ! -L "$destination_dir/wp-content/debug.log" ]]

    eval "$(sed -n '/^save_config() {/,/^}/p' "$script")"
    config_file="$fixture/config"
    local_path_prefix=/local/ local_webroot=files local_url=""
    remote_ip_address=example.com remote_user=user remote_path_prefix=/remote/ remote_webroot=files
    plugins_to_install="" backup_db=0 filter_sql=0
    excludes+=(custom-cache)
    save_config
    conf_excludes=()
    source "$config_file"
    [[ ${#conf_excludes[@]} -eq 1 && ${conf_excludes[0]} == custom-cache ]]
    printf '%s: debug log preservation passed\n' "$(basename "$script")"
done
