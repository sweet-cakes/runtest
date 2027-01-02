#!/bin/bash
# GoldClient on a Mac: the checks of the port in one pass, everything for the analysis in one folder
#
#   bash mac-check.sh <game folder> <build folder> ["steps"]
#   bash mac-check.sh ~/GoldClient ~/GoldClient-src/build
#
# Steps, all but soak by default: system units menu map checked full shaders radar bans faults soak
# The game runs from a copy of the folder with the modules of the build over it. Only processes and files of that
# copy are touched; cookies of the pages are put aside and come back at the end. Result: mac-report/ beside the
# current folder, mac-logs.zip and mac-pictures.zip for the card
[ $# -ge 2 ] || { sed -n '2,11p' "$0"; exit 2; }
SRC=$(cd "$1" && pwd) || exit 1; BUILD=$(cd "$2" && pwd) || exit 1; STEPS=${3:-"system units menu map checked full shaders radar bans faults"}
HERE=$PWD; OUT=$HERE/mac-report; W=$(cd "$(mktemp -d "${TMPDIR:-/tmp}/goldclient.XXXXXX")" && pwd -P) || exit 1; G=$W/game; TAG=$(basename "$W")
[ -f "$SRC/cstrike_osx" ] && [ -d "$SRC/cstrike" ] || { echo "no game in $SRC"; exit 1; }
rm -rf "$OUT"; mkdir -p "$OUT"; START=$SECONDS
say() { printf '%s\n' "$*" | tee -a "$OUT/summary.txt"; }

# Cookies and storage of the pages, one for every copy of the game of this user
STORE="HTTPStorages/live.goldclient.webhelper HTTPStorages/live.goldclient.webhelper.binarycookies WebKit/live.goldclient.webhelper"
store_aside() { local f; mkdir -p "$W/store/HTTPStorages" "$W/store/WebKit"; for f in $STORE; do [ -e "$HOME/Library/$f" ] && mv "$HOME/Library/$f" "$W/store/$f"; done; ASIDE=1; }
store_back() { local f; [ -n "$ASIDE" ] || return; for f in $STORE; do rm -rf "${HOME:?}/Library/$f"; [ -e "$W/store/$f" ] && mv "$W/store/$f" "$HOME/Library/$f"; done; ASIDE=; }

# Processes of the copy: the launcher, all it has started, and the helper of the pages, which is detached
tree() { local c; echo "$1"; for c in $(ps -axo pid=,ppid= | awk -v p="$1" '$2 == p { print $1 }'); do tree "$c"; done; }
# The game itself: the child of the launcher. The helper of the pages is a child of the game
child() { ps -axo pid=,ppid= | awk -v p="$1" '$2 == p { print $1; exit }'; }
helpers() { pgrep -f "$TAG/game/bin/.*webhelper"; }
end() { # <launcher> <signal>
	local all; all=$(tree "$1"); kill "$2" $all 2> /dev/null; sleep 1; kill -0 "$1" 2> /dev/null && { sleep 3; kill -9 $all 2> /dev/null; }; wait "$1" 2> /dev/null
}
finish() { [ -n "$PAGES" ] && kill "$PAGES" 2> /dev/null; [ -n "$GAME" ] && end "$GAME" -9; kill -9 $(helpers) 2> /dev/null; store_back; rm -rf "$W"; }
trap finish EXIT; trap 'exit 130' INT TERM

say "$(date '+%Y-%m-%d %H:%M'), macOS $(sw_vers -productVersion), $(sysctl -n machdep.cpu.brand_string), $(uname -m)"
say "build: $(cd "$BUILD" && git log -1 --format='%h %s' 2> /dev/null || echo 'no commit')"
cp -Rc "$SRC" "$G" 2> /dev/null || cp -R "$SRC" "$G"; [ -d "$BUILD/game" ] && cp -R "$BUILD/game/." "$G/"
rm -rf "$G/logs" "$G/crashdumps" "$G/cstrike_downloads" "$G/cstrike/logs"; chmod +x "$G/cstrike_osx"; xattr -dr com.apple.quarantine "$G" 2> /dev/null

# No server browser at the start, no team window over the pictures, bots, commands of a check once the map is up
perl -0pi -e 's/("auto_open"\s*)"1"/$1"0"/g; s/("Servers"\s*\{)/$1\n\t\t"DialogServerBrowser.res"\n\t\t{\n\t\t\t"auto_open"\t\t"0"\n\t\t}/ unless /auto_open/' "$G/platform/config/InGameDialogConfig.vdf"
grep -q '"auto_open"[[:space:]]*"0"' "$G/platform/config/InGameDialogConfig.vdf" || { echo "the server browser would open at the start"; exit 1; }
perl -pi -e 's/^vgui_menus "1"/vgui_menus "0"/' "$G/cstrike/config.cfg"
printf '\nsv_cheats 1\nbot_enable 1\nbot_join_after_player 0\nbot_quota 12\nbot_quota_mode normal\nmp_freezetime 1\nmp_timelimit 0\nmp_autoteambalance 0\nmp_limitteams 0\ncheck_tour\n' >> "$G/cstrike/listenserver.cfg"
WAITS='alias w5 "wait;wait;wait;wait;wait"
alias w20 "w5;w5;w5;w5"
alias w60 "w20;w20;w20"'
JOIN='fps_max 30
w60
w60
w60
jointeam 5
w20
joinclass 6
w60
w60
god'
tour() { # <name> <commands>: map, a player in the game, the commands, the end of the game
	printf '%s\nalias check_tour "exec check_%s_2.cfg"\nmap de_dust2\n' "$WAITS" "$1" > "$G/cstrike/check_$1.cfg"; printf '%s\n%s\nw60\nquit\n' "$JOIN" "$2" > "$G/cstrike/check_$1_2.cfg"
}
at() { printf 'setpos %s\nw20\nscreenshot\n' "$1"; }
tour places "$(at '-832 -800 177 43 0 0'; at '256 2368 -87 255 0 0'; at '1150 2460 133 225 0 0'; at '-1530 2680 37 315 0 0'; at '-400 800 40 90 0 0'; printf 'impulse 100\n+attack\nw20\n-attack\nw5\nscreenshot\n')"
tour radar "$(printf 'hud_radar 1\n'; at '-832 -800 177 43 0 0'; at '256 2368 -87 255 0 0'; printf 'hud_radar_square 1\nw20\nscreenshot\n')"
printf '%s\nw60\ncrash_test hang 300\n' "$WAITS" > "$G/cstrike/check_hang.cfg"

# start <name> <arguments>...: the game with the full log; its launcher is $GAME
start() {
	local o=$OUT/$1; shift; mkdir -p "$o"; rm -rf "$G/logs" "$G/crashdumps" "$G/cstrike_downloads"; find "$G" -maxdepth 2 -name qconsole.log -delete; touch "$W/begin"; cd "$G"
	./cstrike_osx -game cstrike -noupdate -noservice -diagnostics -condebug -loglevel debug ${WINDOW--windowed -w 1280 -h 800} "$@" > "$o/terminal.txt" 2>&1 & GAME=$!; cd "$HERE"
}
# keep <name>: logs, dumps, pictures and the reports of macOS of the last start
keep() {
	local o=$OUT/$1 f n; cp "$G/logs/goldclient.log" "$o/game.log" 2> /dev/null || touch "$o/game.log"; find "$G" -maxdepth 2 -name qconsole.log -exec cp {} "$o/console.log" \;; find "$G/platform" -name cef.log -size +0 -exec cp {} "$o/pages.log" \; 2> /dev/null
	[ -d "$G/crashdumps" ] && cp -R "$G/crashdumps" "$o/"
	for f in $(find "$G/cstrike_downloads" -name "*.tga" 2> /dev/null); do sips -s format png "$f" --out "$o/$(basename "$f" .tga).png" > /dev/null 2>&1 || cp "$f" "$o/"; done
	# macOS writes its own report half a minute after a crash
	if ls "$o"/crashdumps/*.dmp > /dev/null 2>&1; then
		for n in $(seq 45); do [ -n "$(find ~/Library/Logs/DiagnosticReports -name "cstrike_osx*" -newer "$W/begin" 2> /dev/null)" ] && break; sleep 1; done
		find ~/Library/Logs/DiagnosticReports -name "cstrike_osx*" -newer "$W/begin" -exec cp {} "$o/" \; 2> /dev/null
	fi
}
# game <name> <seconds> <arguments>...: one start, ended by the check after the seconds unless it ends by itself
game() {
	local n=$1 t=$2 s=$SECONDS rc o=$OUT/$1; shift 2; start "$n" "$@"
	while kill -0 $GAME 2> /dev/null && [ $((SECONDS - s)) -lt "$t" ]; do sleep 1; done
	if kill -0 $GAME 2> /dev/null; then end $GAME -TERM; rc="stopped after $t s"; else wait $GAME 2> /dev/null; rc="ended by itself in $((SECONDS - s)) s, code $?"; fi
	GAME=; keep "$n"
	say "$n: $rc; $(grep -aoE 'renderer: [a-z0-9]+' "$o/game.log" | head -1), pictures $(ls "$o"/*.png 2> /dev/null | wc -l | tr -d ' '), dumps $(ls "$o"/crashdumps/*.dmp 2> /dev/null | wc -l | tr -d ' '), errors $(grep -acE ' Error ' "$o/game.log"), warnings $(grep -acE ' Warning ' "$o/game.log")"
	tr -d '\r' < "$o/game.log" | grep -aE ' Error ' | cut -c1-220 | sort | uniq -c | head -5 | while read -r l; do say "    $l"; done
}
LAN="-maxplayers 14 +sv_lan 1 +cl_disablehtmlmotd 1"

for step in $STEPS; do
	say ""; say "== $step"
	case $step in
	system) { date; sw_vers; uname -a; sysctl hw.model machdep.cpu.brand_string hw.memsize hw.ncpu hw.pagesize sysctl.proc_translated; system_profiler SPDisplaysDataType SPAudioDataType; clang --version; ls -la "$G" "$G"/bin/arm64 "$G"/cstrike/bin/arm64; } > "$OUT/system.txt" 2>&1; say "$(grep -E 'Chipset Model|Resolution' "$OUT/system.txt" | tr -s ' ' | tr '\n' ';')" ;;
	units)
		(cd "$BUILD/tests" && ./unittest) > "$OUT/units.log" 2>&1; rc=$?
		say "unit tests: code $rc, $(grep -acE '^\[ +OK +\]' "$OUT/units.log") passed, $(grep -aE '^\[ +FAILED +\]' "$OUT/units.log" | sort -u | wc -l | tr -d ' ') failed"; grep -aE '^\[ +FAILED +\]' "$OUT/units.log" | sort -u | head -12 | while read -r l; do say "    $l"; done ;;
	menu) game menu-default 15; for k in mtl gl31 gl21; do game menu-$k 15 -$k; done ;;
	map) for k in mtl gl31 gl21; do game map-$k 120 -$k $LAN +exec check_places.cfg; done ;;
	checked)
		# Checks of Apple itself on every call of Metal
		export MTL_DEBUG_LAYER=1 MTL_DEBUG_LAYER_ERROR_MODE=nslog; game map-mtl-checked 150 -mtl $LAN +exec check_places.cfg; unset MTL_DEBUG_LAYER MTL_DEBUG_LAYER_ERROR_MODE
		say "    errors found by Metal: $(grep -aE 'Validation|failed assertion' "$OUT/map-mtl-checked/terminal.txt" | grep -avcE 'Validation Enabled')"; grep -a -A2 -E 'Validation|failed assertion' "$OUT/map-mtl-checked/terminal.txt" | grep -avE 'Validation Enabled|^--' | sed -E 's/^.*\] //' | cut -c1-200 | sort | uniq -c | sort -rn | head -8 | while read -r l; do say "    $l"; done ;;
	full) WINDOW=-fullscreen game full-mtl 120 -mtl $LAN +exec check_places.cfg ;;
	shaders) game shaders 40 -mtl -mtl_shadercheck; tr -d '\r' < "$OUT/shaders/game.log" | grep -aE 'shader (check|coverage)' | cut -c1-200 | while read -r l; do say "    $l"; done ;;
	radar) game radar-mtl 120 -mtl $LAN +exec check_radar.cfg ;;
	faults)
		for k in crash fatal oom; do game fault-$k 60 -nomessagebox +crash_test $k; done
		# The launcher keeps the dump of a hang only when the game ends in it: the game is killed, the launcher is not
		start fault-hang -nomessagebox +exec check_hang.cfg; for n in $(seq 60); do grep -aq 'dump held' "$G/logs/goldclient.log" 2> /dev/null && break; sleep 1; done
		kill -9 $(child $GAME); for n in $(seq 30); do kill -0 $GAME 2> /dev/null || break; sleep 1; done; kill -0 $GAME 2> /dev/null && end $GAME -TERM; GAME=; keep fault-hang
		say "fault-hang: dumps $(ls "$OUT"/fault-hang/crashdumps/*.dmp 2> /dev/null | wc -l | tr -d ' ')"; tr -d '\r' < "$OUT/fault-hang/game.log" | grep -aE 'does not answer' | cut -c1-200 | head -3 | while read -r l; do say "    $l"; done ;;
	bans)
		# A ban page inside the text of the server and one by its address. The game is killed 1.5 s after the page, the next start looks for the mark
		o=$OUT/bans; mkdir -p "$o"; store_aside; python3 - 8123 > "$o/server.txt" 2>&1 <<'PY' & PAGES=$!
import http.server, re, socketserver, sys, time
AGE = '; Path=/; Max-Age=31536000'
SEES = "<script>function log(t){navigator.sendBeacon('/log',t)}function sees(w){var s='?';try{s=localStorage.ban}catch(e){s=e.name}log(w+': cookies ['+document.cookie.split('; ').map(function(c){return c.split('=')[0]}).sort().join(' ')+'], localStorage '+s)}</script>"
class H(http.server.BaseHTTPRequestHandler):
    def page(self, body, cookies=()):
        body = ('<!doctype html><meta charset=utf-8>' + SEES + body).encode(); self.send_response(200); self.send_header('Content-Type', 'text/html; charset=utf-8'); self.send_header('Cache-Control', 'no-store')
        self.send_header('Content-Length', str(len(body))); [self.send_header('Set-Cookie', c) for c in cookies]; self.end_headers(); self.wfile.write(body)
    def log_message(self, f, *a): pass
    def do_POST(self): print('PAGE', self.rfile.read(int(self.headers.get('Content-Length', 0))).decode('utf-8', 'replace'), flush=True); self.page('')
    def do_GET(self):
        if 'favicon' in self.path: return self.page('')
        print('GET ', self.path, '<-', '[' + ' '.join(sorted(c.split('=')[0] for c in re.split('; *', self.headers.get('Cookie') or '') if c)) + ']', flush=True)
        if self.path == '/set': self.page("<h1>banned</h1><script>document.cookie='script=1; path=/';localStorage.ban='42';sees('set')</script>", ('year=1' + AGE, 'session=1; Path=/', 'hidden=1; HttpOnly' + AGE))
        elif self.path == '/frame-set': self.page("<h1>banned, in a frame</h1><script>document.cookie='f_script=1; path=/; max-age=31536000';localStorage.ban='43';sees('frame-set')</script>", ('f_year=1' + AGE, 'f_none=1; SameSite=None' + AGE, 'f_lax=1; SameSite=Lax' + AGE))
        else: self.page(f"<h1>{self.path}</h1><script>sees('{self.path[1:]}')</script>")
class S(socketserver.ThreadingMixIn, http.server.HTTPServer):
    daemon_threads = True
    def handle_error(self, *a): pass
    def server_bind(self): socketserver.TCPServer.server_bind(self); self.server_name, self.server_port = 'localhost', self.server_address[1]
S(('0.0.0.0', int(sys.argv[1])), H).serve_forever()
PY
		for k in set view; do
			printf '<html><body bgcolor=#222222><font color=#ffa000><h1>Rules of the server</h1><iframe src="http://127.0.0.1:8123/frame-%s" width=500 height=200></iframe></body></html>' $k > "$G/cstrike/motd_frame-$k.txt"; printf 'http://127.0.0.1:8123/%s' $k > "$G/cstrike/motd_$k.txt"
		done
		for k in frame-set frame-view set view; do
			b=$(grep -c PAGE "$o/server.txt"); start bans -maxplayers 2 +sv_lan 1 +cl_disablehtmlmotd 0 +motdfile motd_$k.txt +map de_dust2
			for n in $(seq 300); do [ "$(grep -c PAGE "$o/server.txt")" -gt "$b" ] && break; sleep 0.2; done; sleep 1.5; end $GAME -9; GAME=; for n in $(seq 50); do helpers > /dev/null || break; sleep 0.2; done; keep bans; mv "$o/game.log" "$o/$k.log"
		done
		kill $PAGES; wait $PAGES 2> /dev/null; PAGES=; store_back
		grep 'view' "$o/server.txt" | while read -r l; do say "    $l"; done
		n=0; for k in f_year f_none f_script; do grep -qE "GET  /frame-view <- .*[[ ]$k[] ]" "$o/server.txt" && n=$((n + 1)); done; for k in year session script hidden; do grep -qE "GET  /view <- .*[[ ]$k[] ]" "$o/server.txt" && n=$((n + 1)); done
		say "    marks of a ban that outlived the game: $n of 7" ;;
	soak)
		start soak -mtl $LAN +map de_dust2; sleep 40
		for n in $(seq ${MINUTES:-60}); do p=$(child $GAME); kill -0 $GAME 2> /dev/null || break; echo "$n min: resident $(($(ps -o rss= -p "$p") / 1024)) MB, $(footprint -p "$p" 2> /dev/null | grep -iE 'phys_footprint:|IOAccelerator|IOSurface' | tr -s ' ' | tr '\n' ';')" >> "$OUT/soak/memory.txt"; sleep 60; done
		kill -0 $GAME 2> /dev/null && alive=yes || alive=NO; end $GAME -TERM; GAME=; keep soak; say "alive at the end: $alive"; sed -n '1p;$p' "$OUT/soak/memory.txt" | while read -r l; do say "    $l"; done ;;
	*) say "unknown step" ;;
	esac
done

say ""; say "done in $((SECONDS - START)) s"
rm -f mac-logs.zip mac-pictures.zip; zip -qr mac-logs.zip mac-report -x '*.png' '*.tga'; zip -qr mac-pictures.zip mac-report -i '*.png' '*.tga'
for f in mac-logs.zip mac-pictures.zip; do [ -f $f ] && echo "$f: $(($(stat -f %z $f) / 1048576)) MB$([ "$(stat -f %z $f)" -gt 33554432 ] && echo ', over the 32 MB of the card: split it')"; done
