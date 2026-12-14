#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")" && pwd)"
OUT_DIR="$ROOT_DIR/dist_ipa"
mkdir -p "$OUT_DIR"

if ! command -v xcodegen >/dev/null 2>&1; then
  echo "Installing xcodegen..."
  HOMEBREW_NO_AUTO_UPDATE=1 HOMEBREW_NO_INSTALL_CLEANUP=1 brew install xcodegen
fi

generate_icons() {
  local src_png="$1"
  local iconset_dir="$2"
  mkdir -p "$iconset_dir"

  for sz in 20 29 40 58 60 76 80 87 120 152 167 180 1024; do
    sips -s format png -z "$sz" "$sz" "$src_png" --out "$iconset_dir/icon_${sz}.png" >/dev/null
  done

  cat > "$iconset_dir/Contents.json" <<'EOF'
{
  "images" : [
    { "idiom" : "iphone", "scale" : "2x", "size" : "20x20", "filename" : "icon_40.png" },
    { "idiom" : "iphone", "scale" : "3x", "size" : "20x20", "filename" : "icon_60.png" },
    { "idiom" : "iphone", "scale" : "2x", "size" : "29x29", "filename" : "icon_58.png" },
    { "idiom" : "iphone", "scale" : "3x", "size" : "29x29", "filename" : "icon_87.png" },
    { "idiom" : "iphone", "scale" : "2x", "size" : "40x40", "filename" : "icon_80.png" },
    { "idiom" : "iphone", "scale" : "3x", "size" : "40x40", "filename" : "icon_120.png" },
    { "idiom" : "iphone", "scale" : "2x", "size" : "60x60", "filename" : "icon_120.png" },
    { "idiom" : "iphone", "scale" : "3x", "size" : "60x60", "filename" : "icon_180.png" },
    { "idiom" : "ipad", "scale" : "1x", "size" : "20x20", "filename" : "icon_20.png" },
    { "idiom" : "ipad", "scale" : "2x", "size" : "20x20", "filename" : "icon_40.png" },
    { "idiom" : "ipad", "scale" : "1x", "size" : "29x29", "filename" : "icon_29.png" },
    { "idiom" : "ipad", "scale" : "2x", "size" : "29x29", "filename" : "icon_58.png" },
    { "idiom" : "ipad", "scale" : "1x", "size" : "40x40", "filename" : "icon_40.png" },
    { "idiom" : "ipad", "scale" : "2x", "size" : "40x40", "filename" : "icon_80.png" },
    { "idiom" : "ipad", "scale" : "1x", "size" : "76x76", "filename" : "icon_76.png" },
    { "idiom" : "ipad", "scale" : "2x", "size" : "76x76", "filename" : "icon_152.png" },
    { "idiom" : "ipad", "scale" : "2x", "size" : "83.5x83.5", "filename" : "icon_167.png" },
    { "idiom" : "ios-marketing", "scale" : "1x", "size" : "1024x1024", "filename" : "icon_1024.png" }
  ],
  "info" : { "author" : "xcode", "version" : 1 }
}
EOF
}

build_one_ipa() {
  local target_name="$1"
  local bundle_id="$2"
  local display_name="$3"
  local icon_png="$4"
  local gz_prefix="$5"
  local out_ipa_name="$6"

  echo "===================================================="
  echo "Building $display_name ($bundle_id) -> $out_ipa_name"
  echo "===================================================="

  local work_dir="$ROOT_DIR/_build_${target_name}"
  rm -rf "$work_dir"
  mkdir -p "$work_dir/Sources" "$work_dir/www" "$work_dir/Assets.xcassets"

  cp "$ROOT_DIR/AppShell.swift" "$work_dir/Sources/AppShell.swift"

  cat "$ROOT_DIR/${gz_prefix}".part* | gunzip > "$work_dir/www/index.html"
  local html_bytes
  html_bytes=$(wc -c < "$work_dir/www/index.html")
  echo "Extracted index.html: ${html_bytes} bytes"

  cat > "$work_dir/Assets.xcassets/Contents.json" <<'EOF'
{ "info" : { "author" : "xcode", "version" : 1 } }
EOF
  generate_icons "$ROOT_DIR/$icon_png" "$work_dir/Assets.xcassets/AppIcon.appiconset"

  cat > "$work_dir/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>zh_CN</string>
    <key>CFBundleDisplayName</key>
    <string>${display_name}</string>
    <key>CFBundleExecutable</key>
    <string>\$(EXECUTABLE_NAME)</string>
    <key>CFBundleIdentifier</key>
    <string>\$(PRODUCT_BUNDLE_IDENTIFIER)</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>${display_name}</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>1.0.0</string>
    <key>CFBundleVersion</key>
    <string>1</string>
    <key>LSRequiresIPhoneOS</key>
    <true/>
    <key>UIFileSharingEnabled</key>
    <true/>
    <key>UILaunchScreen</key>
    <dict/>
    <key>UIRequiresFullScreen</key>
    <true/>
    <key>UIStatusBarHidden</key>
    <true/>
    <key>UIViewControllerBasedStatusBarAppearance</key>
    <true/>
    <key>UISupportedInterfaceOrientations</key>
    <array>
        <string>UIInterfaceOrientationLandscapeLeft</string>
        <string>UIInterfaceOrientationLandscapeRight</string>
    </array>
    <key>UISupportedInterfaceOrientations~ipad</key>
    <array>
        <string>UIInterfaceOrientationLandscapeLeft</string>
        <string>UIInterfaceOrientationLandscapeRight</string>
    </array>
</dict>
</plist>
EOF

  cat > "$work_dir/project.yml" <<EOF
name: ${target_name}
options:
  bundleIdPrefix: com.lastlantern
  deploymentTarget:
    iOS: "15.0"
settings:
  base:
    IPHONEOS_DEPLOYMENT_TARGET: "15.0"
    SWIFT_VERSION: "5.0"
    TARGETED_DEVICE_FAMILY: "1,2"
    SUPPORTS_MACCATALYST: NO
    CODE_SIGN_IDENTITY: ""
    CODE_SIGNING_REQUIRED: NO
    CODE_SIGNING_ALLOWED: NO
    ENABLE_BITCODE: NO
    ASSETCATALOG_COMPILER_APPICON_NAME: AppIcon
    INFOPLIST_FILE: Info.plist
    PRODUCT_BUNDLE_IDENTIFIER: ${bundle_id}
    MARKETING_VERSION: "1.0.0"
    CURRENT_PROJECT_VERSION: "1"
targets:
  ${target_name}:
    type: application
    platform: iOS
    deploymentTarget: "15.0"
    sources:
      - path: Sources
      - path: Assets.xcassets
      - path: www/index.html
        buildPhase: resources
EOF

  pushd "$work_dir" >/dev/null
  xcodegen generate

  xcodebuild build \
    -project "${target_name}.xcodeproj" \
    -scheme "${target_name}" \
    -configuration Release \
    -sdk iphoneos \
    -derivedDataPath "$work_dir/DerivedData" \
    DEVELOPMENT_TEAM="" \
    CODE_SIGN_IDENTITY="" \
    CODE_SIGNING_REQUIRED=NO \
    CODE_SIGNING_ALLOWED=NO

  local built_app="$work_dir/DerivedData/Build/Products/Release-iphoneos/${target_name}.app"
  if [ ! -d "$built_app" ]; then
    echo "ERROR: Built .app not found at $built_app"
    exit 1
  fi

  if [ ! -f "$built_app/index.html" ]; then
    cp "$work_dir/www/index.html" "$built_app/index.html"
  fi

  mkdir -p "$work_dir/ipa_stage/Payload"
  ditto "$built_app" "$work_dir/ipa_stage/Payload/${target_name}.app"

  # Ad-hoc sign bundle structure so SideStore / AltSign / ZSign can parse and re-sign cleanly
  codesign --force --deep --sign - "$work_dir/ipa_stage/Payload/${target_name}.app"

  pushd "$work_dir/ipa_stage" >/dev/null
  zip -qry "$OUT_DIR/${out_ipa_name}" Payload
  popd >/dev/null

  popd >/dev/null
  ls -lh "$OUT_DIR/${out_ipa_name}"
}

build_one_ipa \
  "LastLanternWatchman" \
  "com.lastlantern.watchman" \
  "守夜人档案" \
  "icon_watchman.png" \
  "watchman.html.gz" \
  "LastLantern-Watchman.ipa"

build_one_ipa \
  "LastLanternMidnight" \
  "com.lastlantern.midnightcall" \
  "零点来电" \
  "icon_radio.png" \
  "radio.html.gz" \
  "LastLantern-MidnightCall.ipa"

echo "All IPAs built successfully in $OUT_DIR!"
