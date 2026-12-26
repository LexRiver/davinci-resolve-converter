#!/usr/bin/env bash
set -euo pipefail

dry_run=false
with_jpeg=false
for option in "$@"; do
    case "$option" in
        --dry-run) dry_run=true ;;
        --with-jpeg) with_jpeg=true ;;
        -h|--help) echo 'Usage: ./deploy.sh [--dry-run] [--with-jpeg]'; exit 0 ;;
        *) echo "Unknown option: $option (try --help)" >&2; exit 1 ;;
    esac
done

cd -- "$(dirname -- "$0")/src"
backup="${HOME:?}/.local/share/resolve-convert/retired"
for name in 'Convert MP4 to MOV and Delete MP4' \
            'Convert MP4 to MOV and Delete MP4 and LRF' \
            'Convert MP4 to MOV and use LRF as Proxy'; do
    old="$HOME/.local/share/nautilus/scripts/$name"
    [[ -f "$old" || -L "$old" ]] || continue
    printf 'Archive %s in %s\n' "$old" "$backup"
    if [[ $dry_run == false ]]; then
        mkdir -p -- "$backup"
        mv -T --backup=numbered -- "$old" "$backup/$name"
    fi
done
for file in .local/bin/* .local/share/nautilus/scripts/*; do
    [[ -f "$file" && ! -L "$file" ]] || continue
    if [[ $with_jpeg == false ]]; then
        case ${file##*/} in
            resize-jpg|Resize\ JPG*) continue ;;
        esac
    fi
    target="${HOME:?}/$file"
    printf 'Install %s\n' "$target"
    if [[ $dry_run == false ]]; then
        install -DT -m 755 -- "$file" "$target"
    fi
done
