#!/usr/bin/env bash
set -e

repo_root=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
test_dir=$(mktemp -d)
trap 'rm -rf "$test_dir"' EXIT

print_header() { :; }
print_info() { :; }
print_step() { :; }
print_success() { :; }
print_error() { printf '%s\n' "$*" >&2; }
hostname() {
    touch "$test_dir/hostname-called"
    printf 'technewzealand.org.nz\n'
}

assert_default() (
    HOME=$1 PWD=$2 local_path_prefix=$3
    actual=$(default_local_path_prefix)
    if [[ "$actual" != "$4" ]]; then
        printf 'Expected default <%s>, got <%s> (HOME=%s, PWD=%s)\n' "$4" "$actual" "$HOME" "$PWD" >&2
        exit 1
    fi
)

run_prompt() (
    HOME=$1 PWD=$2 local_path_prefix=$3
    local_webroot=files remote_webroot=files
    remote_ip_address=example.com remote_user=user remote_path_prefix=/remote/
    local_url="" plugins_to_install="" backup_db=0 filter_sql=0
    excludes=()
    prompt_for_config
)

for script in "$repo_root/wp-pull-remote.sh" "$repo_root/wp-push-remote.sh"; do
    eval "$(sed -n '/^default_local_path_prefix() {/,/^}/p' "$script")"
    eval "$(sed -n '/^function prompt_for_config() {/,/^}/p' "$script")"
    eval "$(sed -n '/^extract_domain_from_path() {/,/^}/p' "$script")"
    eval "$(sed -n '/^load_config() {/,/^}/p' "$script")"
    eval "$(sed -n '/^save_config() {/,/^}/p' "$script")"
    config_file="$test_dir/$(basename "$script").conf"

    assert_default /sites/staging.technewzealand.org.nz /sites/technewzealand.org.nz "" /sites/staging.technewzealand.org.nz/
    assert_default /sites/staging.technewzealand.org.nz/ /tmp "" /sites/staging.technewzealand.org.nz/
    assert_default /sites/staging.technewzealand.org.nz/files/public /tmp "" /sites/staging.technewzealand.org.nz/
    assert_default /home/staging /sites/staging.technewzealand.org.nz "" /sites/staging.technewzealand.org.nz/
    assert_default /home/staging /sites/staging.technewzealand.org.nz/files/public "" /sites/staging.technewzealand.org.nz/
    assert_default /sites/staging.technewzealand.org.nz /sites/other /custom/saved/ /custom/saved/
    assert_default /home/staging /tmp "" ""
    assert_default /sites /sites/ "" ""
    assert_default /sites-other/example.com /other/sites/example.com "" ""
    assert_default "" /sites/staging.technewzealand.org.nz "" /sites/staging.technewzealand.org.nz/

    (
        printf 'source_path_prefix="/legacy/"\n' > "$config_file"
        local_path_prefix=""
        unset local_webroot source_path_prefix source_webroot
        load_config
        HOME=/sites/staging.technewzealand.org.nz PWD=/tmp
        [[ $(default_local_path_prefix) == /legacy/ ]]
    )

    printf '\n\n\n\n\n\n' | run_prompt /sites/staging.technewzealand.org.nz /sites/technewzealand.org.nz "" > /dev/null
    grep -qx 'local_path_prefix="/sites/staging.technewzealand.org.nz/"' "$config_file"

    printf '\n\n\n\n\n\n' | run_prompt /sites/staging.technewzealand.org.nz /tmp /custom/saved/ > /dev/null
    grep -qx 'local_path_prefix="/custom/saved/"' "$config_file"

    printf '/manual/site/\n\n\n\n\n\n' | run_prompt /sites/staging.technewzealand.org.nz /tmp "" > /dev/null
    grep -qx 'local_path_prefix="/manual/site/"' "$config_file"

    printf '\n/manual/site/\n\n\n\n\n\n' | run_prompt /home/staging /tmp "" > /dev/null 2> "$test_dir/errors"
    grep -qx 'local_path_prefix="/manual/site/"' "$config_file"
    grep -q 'Local path prefix is required' "$test_dir/errors"

    cp "$config_file" "$test_dir/saved.conf"
    if run_prompt /home/staging /tmp "" < /dev/null > /dev/null 2> "$test_dir/errors"; then
        printf 'Expected closed input to fail\n' >&2
        exit 1
    fi
    grep -q 'Input closed.*Configuration not saved' "$test_dir/errors"
    cmp "$config_file" "$test_dir/saved.conf"

    rm "$config_file"
    if printf '\n' | run_prompt /home/staging /tmp "" > /dev/null 2> "$test_dir/errors"; then
        printf 'Expected closed input after a blank path to fail\n' >&2
        exit 1
    fi
    grep -q 'Local path prefix is required' "$test_dir/errors"
    grep -q 'Input closed.*Configuration not saved' "$test_dir/errors"
    [[ ! -e "$config_file" ]]
    [[ ! -e "$test_dir/hostname-called" ]]
    printf '%s: config defaults passed\n' "$(basename "$script")"
done
