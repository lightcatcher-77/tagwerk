#!/bin/bash
set -eu

[ "${PLATFORM_NAME:-}" = macosx ] || exit 0
app="${TARGET_BUILD_DIR}/${FULL_PRODUCT_NAME}"
destination="$HOME/Applications/Tagwerk.app"
mkdir -p "$HOME/Applications"
staging="$(mktemp -d "$HOME/Applications/.tagwerk-install.XXXXXX")"
trap 'rm -rf "$staging"' EXIT
/usr/bin/ditto "$app" "$staging/Tagwerk.app"
/usr/bin/codesign --verify --deep --strict "$staging/Tagwerk.app"
if [ -e "$destination" ]; then
    mv "$destination" "$staging/previous.app"
fi
if ! mv "$staging/Tagwerk.app" "$destination"; then
    [ ! -e "$staging/previous.app" ] || mv "$staging/previous.app" "$destination"
    exit 1
fi
