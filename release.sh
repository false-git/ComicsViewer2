#!/bin/bash
set -euo pipefail

# このスクリプトはリポジトリ直下から実行する。
cd "$(dirname "$0")"

app_name="ComicsViewer2.app"
derived_data=".build/release"
build_app="$derived_data/Build/Products/Release/$app_name"
install_dir="${INSTALL_DIR:-/Applications}"
destination="$install_dir/$app_name"
staging="$install_dir/.$app_name.staged"
previous="$install_dir/.$app_name.previous"

cleanup() {
    status=$?
    trap - EXIT INT TERM HUP

    # 置き換えの途中で失敗した場合は、退避した既存アプリを元に戻す。
    if [[ $status -ne 0 && -d "$previous" && ! -d "$destination" ]]; then
        if ! mv "$previous" "$destination"; then
            echo "error: failed to restore the previous application: $destination" >&2
            status=1
        fi
    fi

    rm -rf "$staging"

    # ビルド用の derivedData は成功・失敗にかかわらず削除する。
    rm -rf "$derived_data"
    exit "$status"
}

trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
trap 'exit 129' HUP

mkdir -p "$install_dir"

# 前回の中断で退避ファイルだけが残っている場合は、先に戻しておく。
if [[ ! -d "$destination" && -d "$previous" ]]; then
    mv "$previous" "$destination"
fi

xcodegen generate

rm -rf "$derived_data"
xcodebuild -project ComicsViewer2.xcodeproj -scheme ComicsViewer2 \
    -configuration Release -derivedDataPath "$derived_data" \
    ARCHS="arm64 x86_64" ONLY_ACTIVE_ARCH=NO CODE_SIGNING_ALLOWED=NO \
    build

if [[ ! -d "$build_app" ]]; then
    echo "error: Release build not found: $build_app" >&2
    exit 1
fi

archs="$(lipo -archs "$build_app/Contents/MacOS/ComicsViewer2")"
if [[ "$archs" != *arm64* || "$archs" != *x86_64* ]]; then
    echo "error: Universal 2 build expected, got: $archs" >&2
    exit 1
fi

# 先に新しいビルドをステージングし、成功してから置き換える。
rm -rf "$staging"
ditto "$build_app" "$staging"

rm -rf "$previous"
if [[ -d "$destination" ]]; then
    mv "$destination" "$previous"
fi

if ! mv "$staging" "$destination"; then
    if [[ -d "$previous" ]]; then
        mv "$previous" "$destination"
    fi
    exit 1
fi

rm -rf "$previous"
echo "installed: $destination"
