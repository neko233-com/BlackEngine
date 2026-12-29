#!/bin/sh
# BlackEngine Full, per-user installation. No sudo and no changes to PATH.
set -eu
umask 077
PATH=/usr/bin:/bin:/usr/sbin:/sbin
LC_ALL=C
export PATH LC_ALL
unset CDPATH UNZIP UNZIPOPT ZIPINFO ZIPINFOOPT

usage() {
    cat <<'HELP'
Usage: sh install.sh [--version X.Y.Z] [--destination PARENT] [--verify-only]
       sh install.sh --package FILE [--checksums SHA256SUMS.txt] [--destination PARENT] [--verify-only]

Without --package, download the latest stable BlackEngine release or the
specified stable version. Offline packages may also use X.Y.Z-preview.N.
The checksum file defaults to SHA256SUMS.txt beside the local package.
Default destination: ~/Applications (macOS) or ~/.local/opt (Linux).
Existing installations are preserved in a backup directory on upgrade.
HELP
}
die() { printf 'BlackEngine: %s\n' "$*" >&2; exit 1; }
version=latest
package=
checksums=
destination=
verify=0
while [ "$#" -gt 0 ]; do
    case "$1" in
        --help|-h) usage; exit 0 ;;
        --verify-only) verify=1 ;;
        --version|--package|--checksums|--destination)
            if [ "$#" -lt 2 ] || [ -z "$2" ]; then die "Missing argument for $1"; fi
            case "$2" in --*) die "Missing argument for $1" ;; esac
            case "$1" in
                --version) version=$2 ;;
                --package) package=$2 ;;
                --checksums) checksums=$2 ;;
                --destination) destination=$2 ;;
            esac
            shift ;;
        *) die "Unknown option $1. See --help." ;;
    esac
    shift
done
if [ -z "$package" ] && [ -n "$checksums" ]; then die '--checksums requires --package.'; fi
case "$(uname -s)/$(uname -m)" in
    Darwin/arm64) platform=macos-arm64; extension=dmg; name=BlackEngine.app ;;
    Darwin/*) die 'Use a native Apple Silicon shell. Intel Macs are unsupported.' ;;
    Linux/x86_64) platform=linux-x64; extension=zip; name=BlackEngine ;;
    Linux/aarch64) platform=linux-arm64; extension=zip; name=BlackEngine ;;
    *) die 'Unsupported installation host.' ;;
esac
if [ "$verify" -eq 0 ] && [ -z "$destination" ]; then
    case "$extension" in
        dmg) destination=${HOME:?Missing HOME}/Applications ;;
        zip) destination=${HOME:?Missing HOME}/.local/opt ;;
    esac
fi
case "$destination" in /*) ;; *) destination=$PWD/$destination ;; esac
target=$destination/$name
suffix=-$platform-Full.$extension
release=https://github.com/neko233-com/BlackEngine/releases
semver='(0|[1-9][0-9]?[0-9]?)\.(0|[1-9][0-9]?[0-9]?)\.(0|[1-9][0-9]?[0-9]?)'
if [ -n "$package" ]; then semver="$semver(-preview\.(0|[1-9][0-9]?[0-9]?))?"; fi
valid_version() {
    case "$1" in ''|*[!0-9.a-z-]*) return 1 ;; esac
    printf '%s\n' "$1" | grep -Eq "^$semver$"
}
if [ "$version" != latest ]; then
    version=${version#v}
    valid_version "$version" || die 'Use a stable version X.Y.Z or specify a local preview package.'
fi

tmp=
stage=
backup=
mounted=
locked=
cleanup() {
    status=$?
    trap - 0 HUP INT TERM
    set +e
    if [ -n "$backup" ] && [ -d "$backup/$name" ] && [ ! -e "$target" ] && [ ! -L "$target" ]; then
        mv "$backup/$name" "$target" && rmdir "$backup"
    fi
    if [ -n "$stage" ]; then rm -rf "$stage"; fi
    if [ -n "$locked" ]; then rmdir "$destination/.BlackEngine.install.lock"; fi
    if [ -n "$mounted" ] && ! hdiutil detach -quiet "$mounted"; then
        printf 'Eject %s before removing %s.\n' "$mounted" "$tmp" >&2
        exit 1
    fi
    if [ -n "$tmp" ]; then rm -rf "$tmp"; fi
    exit "$status"
}
trap cleanup 0
trap 'exit 1' HUP INT TERM
if [ -z "$package" ] || [ "$verify" -eq 0 ]; then
    temp_base=${TMPDIR:-/tmp}
    case "$temp_base" in /*) ;; *) die 'TMPDIR must be an absolute path.' ;; esac
    tmp=$(mktemp -d "$temp_base/blackengine-install.XXXXXXXX")
fi
download() {
    command -v curl >/dev/null || die 'curl is required for online installation.'
    url=$1; output=$2; shift 2
    status=$(curl -q --fail --silent --show-error --location --proto '=https' --proto-redir '=https' \
        --max-redirs 8 --retry 2 --connect-timeout 20 --max-time 900 "$@" \
        --output "$output" --write-out '%{http_code}' "$url") || die "Cannot download $url"
    [ "$status" = 200 ] && [ -s "$output" ] || die "Expected HTTP 200 and a non-empty file from $url."
}
if [ -n "$package" ]; then
    case "$package" in /*) ;; *) package=$PWD/$package ;; esac
    if [ ! -f "$package" ] || [ ! -s "$package" ] || [ -L "$package" ]; then
        die 'Expected a non-empty regular package file.'
    fi
    leaf=${package##*/}
    selected=${leaf#blackengine-}
    selected=${selected%"$suffix"}
    if ! valid_version "$selected" || [ "$leaf" != "blackengine-$selected$suffix" ]; then
        die "Expected the original BlackEngine $platform Full .$extension filename."
    fi
    [ "$version" = latest ] || [ "$selected" = "$version" ] || die 'The local package does not match --version.'
    version=$selected
    if [ -z "$checksums" ]; then checksums=${package%/*}/SHA256SUMS.txt; fi
else
    prefix=$release/latest/download
    if [ "$version" != latest ]; then prefix=$release/download/v$version; fi
    checksums=$tmp/SHA256SUMS.txt
    download "$prefix/SHA256SUMS.txt" "$checksums" --max-filesize 1048576
fi
if [ ! -f "$checksums" ] || [ -L "$checksums" ] || [ "$(wc -c < "$checksums")" -gt 1048576 ]; then
    die 'Expected a regular SHA256SUMS.txt (up to 1 MiB).'
fi
# Select one exact basename. Never pass the manifest to a command that opens
# paths from it. Bind the download to the chosen version even if latest moves.
selection=$(awk -v suffix="$suffix" -v version="$version" '
    { sub(/\r$/, "") }
    !length { next }
    length($1) != 64 || $1 !~ /^[0-9a-fA-F]+$/ || substr($0,65,2) !~ /^ [ *]$/ ||
        substr($0,67) !~ /^[A-Za-z0-9][A-Za-z0-9_.-]*$/ { exit 1 }
    {
        file=substr($0,67)
        if (substr(file,1,12)!="blackengine-" || substr(file,length(file)-length(suffix)+1)!=suffix) next
        v=substr(file,13,length(file)-12-length(suffix))
        if (version=="latest" ? v ~ /-/ : version!=v) next
        count++; print tolower($1),file
    }
    END { if (count!=1) exit 1 }
' < "$checksums") || die "Expected one valid $platform Full .$extension entry in SHA256SUMS.txt."
expected=${selection%% *}
leaf=${selection#* }
version=${leaf#blackengine-}
version=${version%"$suffix"}
valid_version "$version" || die 'Invalid version in SHA256SUMS.txt.'
if [ -z "$package" ]; then
    package=$tmp/$leaf
    download "$release/download/v$version/$leaf" "$package"
elif [ "$verify" -eq 0 ]; then
    cp "$package" "$tmp/$leaf"
    package=$tmp/$leaf
fi
case "$extension" in
    dmg) hash=$(shasum -a 256 < "$package") ;;
    zip) hash=$(sha256sum < "$package") ;;
esac
[ "${hash%% *}" = "$expected" ] || die "SHA-256 mismatch: $leaf"
printf 'Verified %s  %s\n' "$expected" "$leaf"
if [ "$verify" -eq 1 ]; then exit 0; fi

mkdir -p "$destination"
mkdir "$destination/.BlackEngine.install.lock" || die 'Another installation is in progress or the destination is not writable.'
locked=1
stage=$(mktemp -d "$destination/.blackengine-new.XXXXXXXX")
valid_payload() {
    for executable in "$1/be" "$1/bootstrap/$platform/bin/Editor"; do
        if [ ! -f "$executable" ] || [ -L "$executable" ] || [ ! -x "$executable" ]; then return 1; fi
    done
    [ -f "$1/distribution.json" ] && [ ! -L "$1/distribution.json" ] &&
        grep -Fq '"schema":"be.desktop-distribution/1"' "$1/distribution.json" &&
        grep -Fq '"profile":"Full"' "$1/distribution.json" &&
        grep -Fq "\"target\":\"$platform\"" "$1/distribution.json"
}
if [ "$extension" = dmg ]; then
    mkdir "$tmp/volume"
    hdiutil attach -readonly -nobrowse -noautoopen -quiet -mountpoint "$tmp/volume" "$package"
    mounted=$tmp/volume
    if [ ! -d "$mounted/$name" ] || [ -L "$mounted/$name" ]; then die 'Missing BlackEngine.app in disk image.'; fi
    ditto "$mounted/$name" "$stage/$name"
    hdiutil detach -quiet "$mounted"
    mounted=
    codesign --verify --strict "$stage/$name" || die 'Application signature check failed.'
    payload=$stage/$name/Contents/Resources/BlackEngine
    [ -x "$stage/$name/Contents/MacOS/BlackEngine" ] || die 'Missing BlackEngine launcher.'
    [ "$(plutil -extract CFBundleIdentifier raw -o - "$stage/$name/Contents/Info.plist")" = com.neko233.blackengine.editor ] ||
        die 'Unexpected application identifier.'
    [ "$(plutil -extract BlackEngineRelease raw -o - "$stage/$name/Contents/Info.plist")" = "$version" ] ||
        die 'Unexpected disk image version.'
else
    # Only a single Full tree with ordinary files and directories is valid.
    folder=${leaf%.zip}
    unzip -Z1 "$package" > "$tmp/entries" || die 'The Linux installer needs Info-ZIP unzip.'
    awk -v root="$folder/" 'index($0,root)!=1 || /[^A-Za-z0-9_.+\/-]/ || /\/\.\.?\/|\/\.\.?$|\/\// || seen[$0]++ { exit 1 }' \
        < "$tmp/entries" || die 'Unexpected ZIP path.'
    unzip -Z -l "$package" > "$tmp/types" || die 'Cannot inspect ZIP entries.'
    if grep -Eq '^[blcps]' "$tmp/types"; then die 'Links and special files are forbidden.'; fi
    unzip -nq "$package" -d "$stage"
    mv "$stage/$folder" "$stage/$name"
    payload=$stage/$name
fi
if ! valid_payload "$payload" || ! grep -Fq "\"release\":\"$version\"" "$payload/distribution.json"; then
    die "Expected a complete BlackEngine $platform Full payload at version $version."
fi
if [ -e "$target" ] || [ -L "$target" ]; then
    if [ ! -d "$target" ] || [ -L "$target" ]; then die "Refusing to replace $target"; fi
    old=$target
    if [ "$extension" = dmg ]; then old=$target/Contents/Resources/BlackEngine; fi
    valid_payload "$old" || die "The existing directory is not a BlackEngine installation: $target"
    backup=$(mktemp -d "$destination/BlackEngine-backup.XXXXXXXX")
    mv "$target" "$backup/$name"
fi
mv "$stage/$name" "$target"
printf 'Installed BlackEngine %s at %s\n' "$version" "$target"
if [ -n "$backup" ]; then printf 'Previous installation saved in %s\n' "$backup"; fi
