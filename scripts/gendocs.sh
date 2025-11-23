#!/usr/bin/env bash
set -Eeuo pipefail
shopt -s inherit_errexit

declare -g script_path script_name script_dir repo_root
script_path="$(readlink -e "${BASH_SOURCE[0]}")"
script_name="$(basename "$script_path")"
script_dir="$(realpath -m "$script_path/..")"
repo_root="$(realpath -m "$script_dir/..")"

declare -g source_script="${repo_root}/sway-scratch"
declare -gA targets=(
    [readme]="$repo_root/README.md"
)
declare -gi copyright_start=2019
declare -gA sections

get_copyright_year() {
    local current_year
    current_year="$(date +%Y)"
    if [[ $current_year -eq $copyright_start ]]; then
        echo ""
    else
        echo "-$current_year"
    fi
}

add_section() {
    local section=""
    local -i is_code=0
    local lang=""
    
    local opt OPTARG
    local -i OPTIND
    while getopts "s:cC:" opt "$@"; do
        case "$opt" in
            s) section="$OPTARG" ;;
            c) is_code=1 ;;
            C) is_code=1; lang="$OPTARG" ;;
            \?) return 1 ;;
        esac
    done
    shift $((OPTIND - 1))
    
    local -a lines=('')
    [[ $is_code -eq 1 ]] && lines+=('```'"${lang:-}" '')
    
    mapfile -tO ${#lines[@]} lines
    
    [[ $is_code -eq 1 ]] && lines+=('' '```')
    
    sections["$section"]="$(printf '%s\n' "${lines[@]}")"$'\n'
}

update_section() {
    local section="$1"
    local content="${sections[$section]}"
    local target="$2"
    
    awk <"$target" -v "section=$section" -v "content=$content" '
        BEGIN { in_section = 0 }
        {
            if (match($0, "^<!-- " section " -->$")) {
                in_section = 1
                print $0
                print content
                next
            }
            if (match($0, "^<!-- /" section " -->$")) {
                in_section = 0
                print $0
                next
            }
        }
        in_section == 0 { print $0 }
    '
}

generate_readme() {
    add_section -s USAGE -c <<< "$("$source_script" -h 2>&1)"
    add_section -s LICENSE << EOF
&copy; ${copyright_start}$(get_copyright_year) Maddison Hellstrom
Released under the MIT License.
EOF
}

process_target() {
    local target_name="$1"
    local target_file="${targets[$target_name]}"
    
    [[ -e "$target_file" ]] || {
        echo "error: target file not found: $target_file" >&2
        return 1
    }
    
    sections=()
    "generate_${target_name}" || {
        echo "error: failed to generate target: $target_name" >&2
        return 1
    }
    
    local section
    for section in "${!sections[@]}"; do
        update_section "$section" "$target_file" > "${target_file}.tmp"
        mv "${target_file}.tmp" "$target_file"
    done
}

show_usage() {
    cat << EOF
usage: $script_name [options] [targets...]

options:
  -h    show this help message

targets:
  $(printf '%s\n  ' "${!targets[@]}")

if no targets specified, all targets will be processed
EOF
}

main() {
    local opt OPTARG
    local -i OPTIND
    
    while getopts "h" opt "$@"; do
        case "$opt" in
            h) show_usage; return 0 ;;
            \?) return 1 ;;
        esac
    done
    shift $((OPTIND - 1))
    
    local -a selected_targets=("${!targets[@]}")
    [[ $# -gt 0 ]] && selected_targets=("$@")
    
    local target_name
    for target_name in "${selected_targets[@]}"; do
        [[ -v "targets[$target_name]" ]] || {
            echo "error: unknown target: $target_name" >&2
            return 1
        }
        process_target "$target_name"
    done
}

main "$@"
