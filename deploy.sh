#!/usr/bin/env bash
set -euo pipefail

usage() {
    cat <<'EOF'
Usage: ./deploy.sh [--dry-run] [--cli-only] [--with-jpeg]
                   [--edition studio|free] [--codec CODEC] [--proxy-codec CODEC]
Default: install CLI and Nautilus shortcuts, keeping existing codec preferences.
New installations default to Studio. See resolve-convert --help for codecs.
EOF
}

dry_run=false
with_jpeg=false
nautilus=true
settings=()
while (( $# )); do
    case "$1" in
        --dry-run) dry_run=true ;;
        --with-jpeg) with_jpeg=true ;;
        --cli-only) nautilus=false ;;
        --edition|--codec|--proxy-codec)
            (( $# >= 2 )) && [[ $2 != -* ]] || { usage >&2; exit 1; }
            settings+=("$1" "$2")
            shift ;;
        -h|--help) usage; exit 0 ;;
        *) echo "Unknown option: $1 (try --help)" >&2; exit 1 ;;
    esac
    shift
done

cd -- "$(dirname -- "$0")/src"
data="${HOME:?}/.local/share/resolve-convert"
if (( ${#settings[@]} )); then
    defaults=$(bash .local/bin/resolve-convert "${settings[@]}" --show-settings)
    printf 'Set defaults in %s/defaults: %s\n' "$data" "$defaults"
    if [[ $dry_run == false ]]; then
        mkdir -p -- "$data"
        tmp=$(mktemp -- "$data/.defaults.XXXXXXXX")
        printf '%s\n' "$defaults" > "$tmp"
        mv -T -- "$tmp" "$data/defaults"
    fi
fi

files=(.local/bin/*)
if [[ $nautilus == true ]]; then
    files+=(.local/share/nautilus/scripts/*)
    for name in 'Convert MP4 to MOV and Delete MP4' \
                'Convert MP4 to MOV and Delete MP4 and LRF' \
                'Convert MP4 to MOV and use LRF as Proxy' \
                'Resize JPG (Custom %)'; do
        old="$HOME/.local/share/nautilus/scripts/$name"
        [[ -f "$old" || -L "$old" ]] || continue
        printf 'Archive %s in %s/retired\n' "$old" "$data"
        if [[ $dry_run == false ]]; then
            mkdir -p -- "$data/retired"
            mv -T --backup=numbered -- "$old" "$data/retired/$name"
        fi
    done
fi
for file in "${files[@]}"; do
    [[ -f "$file" && ! -L "$file" ]] || continue
    if [[ $with_jpeg == false ]]; then
        case ${file##*/} in
            resize-jpg|Resize\ JPG*) continue ;;
        esac
    fi
    target="$HOME/$file"
    printf 'Install %s\n' "$target"
    if [[ $dry_run == false ]]; then
        install -DT -m 755 -- "$file" "$target"
    fi
done
