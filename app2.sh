#!/bin/bash
# The question about the microphone as a player meets it: the first start from the icon, a real press on Allow, the second start: app2.sh <folder with game/>
cd "$(dirname "$0")" || exit 1; HERE=$PWD; W=$(cd "$1" && pwd); R=$HERE/report; rm -rf "$R"; mkdir -p "$R"; A=$W/GoldClient.app; G="$HOME/Library/Application Support/GoldClient"; L="$G/logs/goldclient.log"
say() { printf '%s\n' "$*" | tee -a "$R/summary.txt"; }
show() { while IFS= read -r l; do say "    ${l:0:420}"; done; }
say "$(sw_vers -productVersion) $(uname -m)"
mkdir -p "$A/Contents/Resources"; cp -Rc "$W/game" "$A/Contents/Resources/game"; tar -xzf seal.tar.gz -C "$W"; rm -rf "$G" "$G.part"; clang -o "$W/input" input.c -framework ApplicationServices || exit 1
grep -q '"auto_open"[[:space:]]*"0"' "$A/Contents/Resources/game/platform/config/InGameDialogConfig.vdf" || { say "the list of servers would open: stop"; exit 1; }
codesign --verify --strict "$A" 2>&1 | show; T0=$(date '+%Y-%m-%d %H:%M:%S')
tcc() { sudo log show --start "$1" --style compact --predicate 'process == "tccd" AND eventMessage CONTAINS "goldclient"' 2> /dev/null; }
begin() { T=$(date '+%Y-%m-%d %H:%M:%S'); S=$SECONDS; open "$A" --args -noupdate -noservice -loglevel debug -logflush -windowed -w 1280 -h 720; for n in $(seq 60); do grep -aq '> sound init' "$L" 2> /dev/null && break; sleep 0.5; done; say "    sound is being opened $((SECONDS - S)) s after the start"; }
finish() { pkill -f "Application Support/GoldClient/cstrike_osx"; sleep 2; pkill -9 -f "Application Support/GoldClient"; sleep 1; cp "$L" "$R/$1.log"; rm -rf "$G/logs"; }
say "== first start"; begin; s=$SECONDS
for n in $(seq 30); do screencapture -x "$R/wait-$n.png"; tcc "$T" | grep -q AUTHREQ_PROMPTING && break; grep -aq '< sound init' "$L" && break; sleep 1; done
say "    the system asks $((SECONDS - s)) s later"; tcc "$T" | grep -E 'PROMPT|ATTRIBUTION|RESULT' | tail -5 | show; sleep 3; screencapture -x "$R/question.png"; ls "$R"/wait-*.png | tail -n +3 | sed '$d' | xargs rm -f
sw_vers -productVersion | grep -q ^15 && P="1018 365" || P="1018 365"
"$W/input" click $P | show; sleep 2; screencapture -x "$R/pressed.png"; grep -aq '< sound init' "$L" && say "    pressed Allow at $P: the game goes on" || { say "    the press at $P did nothing"
	osascript -e 'tell application "System Events" to tell (first process whose name contains "UserNotificationCenter") to click button "Allow" of window 1' 2>&1 | show; sleep 2; screencapture -x "$R/pressed2.png"; grep -aq '< sound init' "$L" && say "    pressed Allow by its name: the game goes on" || say "    still waits"; }
sleep 6; screencapture -x "$R/menu.png"; finish first; sudo sqlite3 "$HOME/Library/Application Support/com.apple.TCC/TCC.db" "SELECT service, client, client_type, auth_value, auth_reason, length(csreq) FROM access WHERE client LIKE '%goldclient%';" | show
for k in second third; do
	[ $k = third ] && { printf '\n' >> "$G/cstrike_osx"; say "== third start, cstrike_osx is of another version"; } || say "== second start"
	begin; s=$SECONDS; for n in $(seq 20); do grep -aq '< sound init' "$L" && break; sleep 1; done; say "    sound: $(tr -d '\r' < "$L" | grep -a '< sound init' | cut -c1-100), waited $((SECONDS - s)) s"; sleep 5; screencapture -x "$R/$k.png"
	say "    questions of the system: $(tcc "$T" | grep -c AUTHREQ_PROMPTING)"; finish $k
done
tcc "$T0" > "$R/tcc.txt"; say "done in $SECONDS s"
