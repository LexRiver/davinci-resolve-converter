#!/usr/bin/env bash
set -euo pipefail

usage() {
    cat <<'EOF'
Usage: ./install.sh [--dry-run] [--cli-only|--no-nautilus] [--gui] [--with-jpeg]
                    [--edition studio|free|both] [--codec CODEC] [--proxy-codec CODEC]
With both, the regular shortcuts default to Studio and extra Free actions use Free defaults.
--gui adds the GTK desktop app. --no-nautilus skips all menu changes.
Default: install CLI and Nautilus shortcuts, keeping existing codec preferences.
New installations default to Studio. See resolve-convert --help for codecs.
EOF
}

dry_run=false
with_jpeg=false
nautilus=true
gui=false
cli_only=false
settings=()
while (( $# )); do
    case "$1" in
        --dry-run) dry_run=true ;;
        --with-jpeg) with_jpeg=true ;;
        --cli-only) nautilus=false; cli_only=true ;;
        --no-nautilus) nautilus=false ;;
        --gui) gui=true ;;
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
defaults=$(bash .local/bin/resolve-convert "${settings[@]}" --show-settings)
edition=${defaults%% *}
if [[ $gui == true ]]; then
    if [[ $cli_only == true ]]; then
        echo 'Use --gui --no-nautilus for a GUI without menu integration.' >&2
        exit 1
    fi
    if ! /usr/bin/python3 -c 'import gi; gi.require_version("Gtk", "4.0"); gi.require_version("Adw", "1"); from gi.repository import Gtk,Adw; assert Gtk.get_minor_version() >= 12 and Adw.get_minor_version() >= 5' 2>/dev/null; then
        echo 'GUI requires system Python 3 with PyGObject, GTK 4.12+ and Libadwaita 1.5+.' >&2
        [[ $dry_run == true ]] || exit 1
    fi
fi
if [[ $edition == both ]]; then
    encoders=$(ffmpeg -hide_banner -encoders | awk '{print $2}') || exit 1
    for encoder in dnxhd prores_ks libx264 pcm_s24le aac; do
        if ! grep -qx "$encoder" <<< "$encoders"; then
            echo "Missing FFmpeg encoder: $encoder. Install a full FFmpeg build." >&2
            [[ $dry_run == true ]] || exit 1
        fi
    done
fi
if (( ${#settings[@]} )); then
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
    if [[ $nautilus == false && ${file##*/} == resolve-menu ]]; then continue; fi
    if [[ $gui == false && ${file##*/} == resolve-convert-gui ]]; then continue; fi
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

if [[ $nautilus == true ]]; then
    for file in .local/share/nautilus/scripts/'Convert MP4'* .local/share/nautilus/scripts/'Generate Proxy from MOV'; do
        target="$HOME/${file%/*}/Free - ${file##*/}"
        if [[ $edition == both ]]; then
            printf 'Install %s\n' "$target"
            if [[ $dry_run == false ]]; then
                tmp=$(mktemp)
                sed 's|resolve-menu" |resolve-menu" --edition free |' "$file" > "$tmp"
                install -DT -m 755 -- "$tmp" "$target"
                rm -- "$tmp"
            fi
        elif [[ -f $target && ! -L $target ]] && grep -Eq 'resolve-(convert|menu)" --edition free ' "$target"; then
            printf 'Archive %s in %s/retired\n' "$target" "$data"
            if [[ $dry_run == false ]]; then
                mkdir -p -- "$data/retired"
                mv -T --backup=numbered -- "$target" "$data/retired/${target##*/}"
            fi
        fi
    done
fi

if [[ $gui == true ]]; then
    launcher="$HOME/.local/share/applications/io.github.LexRiver.ResolveConverter.desktop"
    printf 'Install %s\n' "$launcher"
    if [[ $dry_run == false ]]; then
        tmp=$(mktemp)
        cat > "$tmp" <<'EOF'
[Desktop Entry]
Type=Application
Name=Resolve Converter
Comment=Convert MP4 recordings and generate editing proxies
Icon=video-x-generic
Exec=sh -c "exec \\"\\$HOME/.local/bin/resolve-convert-gui\\" \\"\\$@\\"" resolve-convert-gui %F
Terminal=false
Categories=AudioVideo;Video;
MimeType=video/mp4;video/quicktime;
EOF
        install -DT -m 644 -- "$tmp" "$launcher"
        rm -- "$tmp"
    fi
fi
