#!/usr/bin/env bash
# Assemble build/Nacre.app for this Mac: the app with d1 and LFM3 from
# models/, without the Gemma and Parakeet runtimes build_app.sh embeds.
#
# It has its own bundle id, so its settings and privacy grants are not
# Skyfall's.
#
# With --partage: build/partage/Nacre.dmg, for other Macs. That app carries
# llama-server and downloads its models at first launch (nacre-models.lock).
# A fresh clone needs nothing else: the engine is fetched if it is not there.
# SIGN_IDENTITY="Developer ID Application: …" signs it; without one macOS warns.
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
app="$root/build/Nacre.app"
share=""
[[ "${1:-}" == --partage ]] && share=1 && app="$root/build/partage/Nacre.app"
bundle_id="local.survol"
source "$root/config/app.env"

# llama.cpp, kept out of the repository: its official build, checked.
llama_build=b13660
llama_sha256=14d86f3e73cc6635c529567bf4dd3435bb9b3bd466516bb3e1b37daa03a9eb4a
if [[ -n "$share" && ! -x "$root/models/llama/llama-server" ]]; then
	archive="$(mktemp)"
	curl -fL --progress-bar -o "$archive" "https://github.com/ggml-org/llama.cpp/releases/download/$llama_build/llama-$llama_build-bin-macos-arm64.tar.gz"
	echo "$llama_sha256  $archive" | shasum -a 256 -c - >/dev/null || { echo "llama.cpp: not the expected file" >&2; rm -f "$archive"; exit 1; }
	mkdir -p "$root/models/llama"
	tar xzf "$archive" --strip-components 1 -C "$root/models/llama"
	rm -f "$archive"
fi

(cd "$root/swift" && swift build -c release --product SkyfallApp)
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp "$root/swift/.build/release/SkyfallApp" "$app/Contents/MacOS/Nacre"
cp "$root/keymap.json" "$app/Contents/Resources/"
cp "$root/config/nacre-models.lock" "$app/Contents/Resources/models.lock"
cp "$root/LICENSE" "$app/Contents/Resources/LICENSE-Skyfall-Nacre.txt"
cp "$root/THIRD_PARTY_NOTICES.md" "$app/Contents/Resources/"
[[ -f "$root/assets/AppIcon.icns" ]] && cp "$root/assets/AppIcon.icns" "$app/Contents/Resources/"
for bundle in "$root/swift/.build/release/"*.bundle; do cp -R "$bundle" "$app/Contents/Resources/"; done

plist="$app/Contents/Info.plist"
set_key() { /usr/libexec/PlistBuddy -c "Add :$1 $2 $3" "$plist" >/dev/null; }
set_key CFBundleName string Nacre
# macOS words its own parts of the app in this language.
set_key CFBundleDevelopmentRegion string en
set_key CFBundleLocalizations array ""
set_key CFBundleLocalizations: string fr
set_key CFBundleLocalizations: string en
set_key CFBundleDisplayName string Nacre
set_key CFBundleIdentifier string "$bundle_id"
set_key CFBundleExecutable string Nacre
set_key CFBundlePackageType string APPL
set_key CFBundleShortVersionString string "$APP_VERSION"
set_key CFBundleVersion string "$APP_BUILD"
set_key CFBundleIconFile string AppIcon
set_key LSMinimumSystemVersion string "$MIN_MACOS"
set_key LSUIElement bool true
set_key NSHighResolutionCapable bool true
# Why macOS is asked for the microphone, the voice and the screen, by language.
because() {
	mkdir -p "$app/Contents/Resources/$1.lproj"
	printf '"NSMicrophoneUsageDescription" = "%s";\n"NSSpeechRecognitionUsageDescription" = "%s";\n"NSScreenCaptureUsageDescription" = "%s";\n' "$2" "$3" "$4" > "$app/Contents/Resources/$1.lproj/InfoPlist.strings"
}
because fr "Nacre écoute tes demandes. Le son est traité sur ce Mac." "Nacre transcrit tes demandes sur ce Mac." "Nacre regarde la fenêtre quand le texte ne suffit pas. Les images restent sur ce Mac."
because en "Nacre listens to your requests. The sound is handled on this Mac." "Nacre writes down what you say on this Mac." "Nacre looks at the window when the text is not enough. The pictures stay on this Mac."
set_key NSMicrophoneUsageDescription string "Nacre listens to your requests. The sound is handled on this Mac."
set_key NSSpeechRecognitionUsageDescription string "Nacre writes down what you say on this Mac."
set_key NSScreenCaptureUsageDescription string "Nacre looks at the window when the text is not enough. The pictures stay on this Mac."

if [[ -n "$share" ]]; then
	# No trials, no development switches: see SharedBuild.swift.
	set_key NacreShared bool true
	llama="$app/Contents/Resources/llama"
	mkdir -p "$llama"
	cp "$root/models/llama/llama-server" "$root/models/llama/LICENSE" "$llama/"
	# Only the libraries the server needs, under the names it asks for.
	copy_needs() {
		local name
		for name in $(otool -L "$1" | awk '/@rpath/ {sub("@rpath/", "", $1); print $1}'); do
			[[ -f "$llama/$name" ]] && continue
			cp -L "$root/models/llama/$name" "$llama/$name"
			copy_needs "$llama/$name"
		done
	}
	copy_needs "$llama/llama-server"
	identity="${SIGN_IDENTITY:--}"
	options=(--force --sign "$identity")
	[[ "$identity" == "-" ]] || options+=(--options runtime --timestamp)
	# Debug symbols name the folders of the Mac that built it.
	strip -S -x "$app/Contents/MacOS/Nacre" 2>/dev/null
	for file in "$llama"/*.dylib "$llama/llama-server"; do codesign "${options[@]}" "$file"; done
	entitlements=()
	[[ -f "$root/config/Skyfall.entitlements" ]] && entitlements=(--entitlements "$root/config/Skyfall.entitlements")
	codesign "${options[@]}" ${entitlements[@]+"${entitlements[@]}"} "$app"
	staging="$(mktemp -d)"
	trap 'rm -rf "$staging"' EXIT
	cp -R "$app" "$staging/"
	ln -s /Applications "$staging/Applications"
	hdiutil create -quiet -volname Nacre -srcfolder "$staging" -ov -format UDZO "$root/build/partage/Nacre.dmg"
	echo "==> $root/build/partage/Nacre.dmg"
	exit
fi

set_key LSEnvironment dict ""
set_key LSEnvironment:SKYFALL_MODEL_PATH string "$root/models"
# With the certificate of setup_local_codesign.sh the privacy grants outlive a
# rebuild; ad hoc they do not.
identity="Skyfall Local Development"
security find-identity -v -p codesigning | grep -Fq "\"$identity\"" || identity="-"
codesign --force --sign "$identity" "$app"

# First run: the Mac's own speech, only while the key is held, and no updates,
# which would come from Skyfall. The language follows the one of the app. Later choices in Settings are kept.
if ! defaults read "$bundle_id" skyfall.voiceEngine >/dev/null 2>&1; then
	defaults write "$bundle_id" skyfall.voiceEngine appleSpeechAnalyzer
	defaults write "$bundle_id" skyfall.onboarding.voiceEngine appleSpeechAnalyzer
	defaults write "$bundle_id" skyfall.voiceActivation holdToTalk
	defaults write "$bundle_id" skyfall.checksForUpdates -bool false
fi
echo "==> $app"
