#!/usr/bin/env bash
# Play a list of requests (bench/french/*.txt, see TrialRun.swift) in the real
# apps, then give back the usual Nacre.
#
#     bash scripts/essai_reel.sh FILE [idle seconds before it starts, 60]
#
# It takes the screen and the keyboard: it starts only once nobody has used
# the Mac for that long and no macOS dialog is open: a dialog comes in front of
# the apps, and only a person may answer it. The app is opened by macOS, not by this shell, so that
# the privacy grants looked at are those of Nacre. Log: FILE with .log.
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
app="$root/build/Nacre.app"
binary="$app/Contents/MacOS/Nacre"
steps="$(cd "$(dirname "$1")" && pwd)/$(basename "$1")"
log="${steps%.txt}.log"
wanted_idle="${2:-60}"

running() { pgrep -f "^$binary" || true; }
quit() {
	local pid
	for pid in $(running); do kill -TERM "$pid" 2>/dev/null || true; done
	for _ in $(seq 30); do [[ -z "$(running)" ]] && return; sleep 0.2; done
	echo "Nacre does not quit" >&2
	exit 1
}
# macOS refuses to open an app that is still on its way out (error -600).
reopen() {
	for _ in 1 2 3 4 5; do
		sleep 1
		open "$app" 2>/dev/null && return
	done
	echo "Nacre did not open again: open \"$app\"" >&2
}

swift - "$wanted_idle" <<'SWIFT'
import CoreGraphics
import Foundation

let wanted = Double(CommandLine.arguments.last ?? "") ?? 60
let dialogs = ["UserNotificationCenter", "universalAccessAuthWarn", "SecurityAgent", "CoreServicesUIAgent"]
var said = false
while true {
    let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? []
    let owner = windows.compactMap { $0[kCGWindowOwnerName as String] as? String }.first { dialogs.contains($0) }
    if let owner, !said { print("waits for the answer to a macOS dialog (\(owner))"); fflush(stdout); said = true }
    let idle = CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: CGEventType(rawValue: ~0)!)
    if owner == nil, idle >= wanted { break }
    Thread.sleep(forTimeInterval: 2)
}
SWIFT
rm -f "$log"
quit
trap 'quit; reopen' EXIT
# SURVOLE_FILES: the only folder a trial looks for files in.
# SURVOLE_PATIENCE: how many seconds a request may take, 14 when not given.
open -n --stderr "$log" ${SURVOLE_FILES:+--env "SURVOLE_FILES=$SURVOLE_FILES"} ${SURVOLE_PATIENCE:+--env "SURVOLE_PATIENCE=$SURVOLE_PATIENCE"} "$app" --args --trial "$steps"
# 40 s a step is far more than one takes.
limit=$((SECONDS + 60 + 40 * $(grep -vc '^#' "$steps")))
until grep -q '^\[trial\] finished' "$log" 2>/dev/null; do
	((SECONDS < limit)) || { echo "gave up after ${SECONDS} s" >&2; break; }
	sleep 1
done

python3 - "$steps" "$log" <<'PY'
import re, sys
steps, log = (open(path, encoding="utf-8", errors="replace").read() for path in sys.argv[1:3])
print(*re.findall(r"may look at the screen: \w+", log))
wanted, asks = None, []
for line in steps.splitlines():
    if line.startswith("# attendu: "): wanted = line[11:]
    elif line.startswith("ask "): asks.append((line[4:], wanted)); wanted = None
said = re.findall(r"\[trial\] \d+/\d+ ask (.*)\n(?:(?!\[trial\] \d+/).*\n)*?\[trial\] *([\d.]+ s), in front: .*?, says: (.*)", log)
answers = {}
for question, time, text in said: answers.setdefault(question, []).append((time, text))
right = checked = 0
for question, wanted in asks:
    time, text = answers.get(question, [("", "no answer in the log")]).pop(0) if answers.get(question) else ("", "no answer in the log")
    mark = "  "
    if wanted:
        checked += 1
        good = bool(re.search(wanted, text, re.I))
        right += good
        mark = "ok" if good else "NO"
    print(f"{mark} {time:>7}  {question}\n             {text[:300]}")
print(f"{right}/{checked}")
PY
