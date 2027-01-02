#!/bin/bash
# The app of a player on a real Mac: its seal by the tools of Apple, the first start from the icon, the second one: app.sh <folder with game/>
cd "$(dirname "$0")" || exit 1; HERE=$PWD; W=$(cd "$1" && pwd); R=$HERE/report; rm -rf "$R"; mkdir -p "$R"; A=$W/GoldClient.app; G="$HOME/Library/Application Support/GoldClient"
say() { printf '%s\n' "$*" | tee -a "$R/summary.txt"; }
show() { while IFS= read -r l; do say "    ${l:0:230}"; done; }
say "$(sw_vers -productVersion) $(uname -m)"
mkdir -p "$A/Contents/Resources"; cp -Rc "$W/game" "$A/Contents/Resources/game"; tar -xzf seal.tar.gz -C "$W"; rm -rf "$G" "$G.part"
grep -q '"auto_open"' "$A/Contents/Resources/game/platform/config/InGameDialogConfig.vdf" || { say "the list of servers would open: stop"; exit 1; }
say "== sound devices"; system_profiler SPAudioDataType 2> /dev/null | grep -E "^ {8}[^ ]|Default|Channels|Transport" | show
say "== seal"; codesign --verify --deep --strict --verbose=2 "$A" 2>&1 | tail -4 | show; codesign -dvv "$A" 2>&1 | grep -E "Identifier|Format|flags|Sealed|Info.plist|TeamID" | show
say "== gatekeeper, as for a download"; xattr -rw com.apple.quarantine "0083;00000000;Safari;" "$A"; spctl --assess --type execute -vv "$A" 2>&1 | show
say "== one file of the game changed"; cp -Rc "$A" "$W/broken.app"; echo x >> "$W/broken.app/Contents/Resources/game/cstrike/game.cfg"; codesign --verify --strict "$W/broken.app" 2>&1 | head -2 | show; rm -rf "$W/broken.app"
# The player allows the app in System Settings: the mark of the bundle itself goes, those of its files stay
xattr -d com.apple.quarantine "$A"; say "== marks of a download left inside: $(xattr -r "$A" 2> /dev/null | grep -c quarantine)"
run() {
	say "== $1"; s=$SECONDS; df=$(df -k "$HOME" | awk 'NR == 2 { print $4 }'); open "$A" --args -noupdate -noservice -loglevel debug -logflush -windowed -w 1280 -h 720 2>&1 | show
	for n in $(seq 60); do [ -f "$G/logs/goldclient.log" ] && break; sleep 0.5; done; say "    log of the game after $((SECONDS - s)) s, disk used $(((df - $(df -k "$HOME" | awk 'NR == 2 { print $4 }')) / 1024)) MB"; sleep 12; screencapture -x "$R/$2.png"; p=$(pgrep -f "Application Support/GoldClient/cstrike_osx" | tail -1); sudo sample "$p" 2 -file "$R/$2.sample.txt" > /dev/null 2>&1; say "    main thread: $(grep -aoE "in (hw|launcher|steamclient|libSDL2|libSDL2-2.0.0|CoreAudio|AudioToolbox|AudioToolboxCore|libAudioToolboxUtility|caulk|libsystem_kernel)[^)]*\)" "$R/$2.sample.txt" | head -60 | uniq | tr "\n" " " | cut -c1-200)"
	ps -axo pid,ppid,command | grep -E "[c]strike_osx|[G]oldClient.app|[w]ebhelper" | cut -c1-150 | show
	lsappinfo list 2> /dev/null | grep -A4 -iE '"GoldClient"|cstrike_osx' | grep -E 'ASN|bundleID|type' | tr -s ' ' | show
	tr -d '\r' < "$G/logs/goldclient.log" | grep -aE "renderer:| Error | Warning |directories" | cut -c1-200 | head -8 | show
	pkill -f "Application Support/GoldClient/cstrike_osx"; sleep 3; pkill -9 -f "Application Support/GoldClient"; sleep 1; cp "$G/logs/goldclient.log" "$R/$2.log"; rm -rf "$G/logs"
}
run "first start from the icon" first
say "== the question of the system"; sudo log show --last 2m --style compact --predicate 'process == "tccd" AND (eventMessage CONTAINS "goldclient" OR eventMessage CONTAINS "PROMPT")' 2> /dev/null | grep -iE "prompt|kTCCServiceMicrophone" | tail -12 | cut -c1-330 | show; ps -axo command | grep -iE "[U]serNotificationCenter|[C]oreServicesUIAgent|[u]niversalAccessAuthWarn" | cut -c1-120 | show
say "== the installed game: $(find "$G" -type f | wc -l | tr -d ' ') files, marks of a download $(xattr -r "$G" 2> /dev/null | grep -c quarantine), unfinished copy $([ -e "$G.part" ] && echo left || echo none)"
codesign --verify --strict "$A" 2>&1 | head -2 | show; say "    the app is whole after the start: $(codesign --verify --strict "$A" 2> /dev/null && echo yes || echo NO)"
# What the player answers about the microphone, where System Settings keeps it: 2 allowed, 0 refused
answer() { sudo sqlite3 "$HOME/Library/Application Support/com.apple.TCC/TCC.db" "INSERT OR REPLACE INTO access (service, client, client_type, auth_value, auth_reason, auth_version, indirect_object_identifier, flags) VALUES ('kTCCServiceMicrophone', 'live.goldclient.app', 0, $1, 4, 1, 'UNUSED', 0);" 2>&1 | show; sudo pkill -9 tccd; sleep 1; }
answer 2; run "second start, the microphone is allowed" allowed
answer 0; run "third start, the microphone is refused" refused
sudo sqlite3 "$HOME/Library/Application Support/com.apple.TCC/TCC.db" "DELETE FROM access WHERE client = 'live.goldclient.app';"; sudo pkill -9 tccd
# A copy that ended half way
rm -rf "$G"; mkdir -p "$G.part/cstrike"; echo half > "$G.part/cstrike/x"; run "start after an interrupted copy" third; say "    left of it: $([ -e "$G/cstrike/x" ] && echo YES || echo nothing)"
codesign -dv "$G/cstrike_osx" 2>&1 | head -6 | show; say "done in $SECONDS s"
