#!/bin/bash
# Checks of a build on a real Mac: run.sh <folder with game/ and tests/>. Results: report/, short lines on the terminal
cd "$(dirname "$0")" || exit 1
HERE=$PWD; W=$(cd "$1" && pwd) || exit 1; G=$W/game; R=$HERE/report; [ -d "$G/bin/arm64" ] && N=arm64 || N=x64; B=$G/bin/$N
rm -rf "$R"; mkdir -p "$R"
say() { printf '%s\n' "$*" | tee -a "$R/summary.txt"; }

# Tests that read sources of the repository, absent here
KNOWN='OpenGLEntryPoints'

# limit <seconds> <command>...: 137 for a command that did not end in time
limit() {
	local t=$1 p w rc; shift
	"$@" & p=$!
	( sleep "$t"; kill -9 $p ) > /dev/null 2>&1 & w=$!
	wait $p; rc=$?
	kill $w 2> /dev/null; wait $w 2> /dev/null
	return $rc
}

system() {
	sw_vers; uname -a; launchctl managername
	sysctl hw.model machdep.cpu.brand_string hw.memsize hw.ncpu hw.pagesize vm.swapusage
	system_profiler SPDisplaysDataType SPAudioDataType
	csrutil status; spctl --status
}

# Signatures as codesign sees them, and every library through the real loader
load() {
	local f bad=0 n=0
	# Intel needs no signature
	[ $N = arm64 ] && while read -r f; do
		file "$f" | grep -q Mach-O || continue
		n=$((n + 1)); codesign --verify --strict --verbose=2 "$f" >> "$R/codesign.txt" 2>&1 || { bad=$((bad + 1)); say "  signature refused: ${f#$W/}"; }
	done < <(find "$W" -type f -size +8k \( -name "*.dylib" -o -name "*_osx" -o -name unittest -o -name "SDL*" \))
	say "signatures: $n files, $bad refused"
	clang -o "$W/load" load.c -Wl,-rpath,"$B" || return
	n=0; bad=0
	for f in "$B"/*.dylib "$G"/cstrike/bin/$N/*.dylib "$G"/valve/bin/$N/*.dylib; do
		n=$((n + 1)); limit 20 "$W/load" "$f" >> "$R/load.txt" 2>&1 || { bad=$((bad + 1)); say "  not loaded: ${f#$G/}"; }
	done
	say "libraries: $n, $bad not loaded"
}

# One part of a test module in a folder of its own: tests write beside themselves
part() {
	local m=$1 n=$2 f=$3 d=$W/t.$2 s=$SECONDS rc
	cp -Rc "$W/tests" "$d" 2> /dev/null || cp -R "$W/tests" "$d"
	cd "$d" && limit 240 ./unittest -module "$m" -filter "$f" > "$R/tests/$n.log" 2>&1; rc=$?
	cd "$HERE"; rm -rf "$d"
	say "  $n: rc $rc, $((SECONDS - s)) s, $(grep -aE 'tests, .* passed' "$R/tests/$n.log" | tail -1 | sed 's/^[^]]*\] *//')"
	tr -d '\r' < "$R/tests/$n.log" | grep -aE "^\[ +FAILED +\]" | grep -vE "$KNOWN" | sort -u | head -12 | while read -r l; do say "    $l"; done
}

units() {
	mkdir -p "$R/tests"; cp "$B"/*.dylib "$W/tests/"; cp -R "$B/SDL2.framework" "$W/tests/"
	local i=0 m f
	{
		for m in tier0_test vstdlib_test tier1_test mathlib_test imagesystem_test vmedia_test telemetry_test vcrashdump_test shaderapi_gl_test shaderapi_mtl_test; do printf '%s\t%s\t%s\n' $m $m '*'; done
		for f in "AppUpdateCrash*;AppUpdateDrop*;AppUpdateEdges*" "AppUpdateFailures*;AppUpdateFaults*;AppUpdateFirstStart*" "AppUpdateForks*;AppUpdateHosts*" \
			"AppUpdateLayout*;AppUpdateManifestCache*;AppUpdateMissingTag*" "AppUpdateModules*;AppUpdatePak*;AppUpdatePatch*;AppUpdatePlatforms*" \
			"AppUpdateRequires*;AppUpdateScenario*;AppUpdateSections*" "AppUpdateShowcase*;AppUpdateSigned*;AppUpdateSplit*" \
			"AppUpdateTagOrder*;AppUpdateTagStates*;AppUpdateTagTarget*;AppUpdateTransaction*" "AppC*;AppD*;AppG*;AppH*;AppI*" "AppL*;AppM*;AppO*;AppR*;AppS*;AppT*;B*;D*;S*;T*;V*"; do
			i=$((i + 1)); printf '%s\t%s\t%s\n' apprun_test apprun.$i "$f"
		done
	} > "$W/parts"
	# Three cores: three parts at a time
	while IFS=$'\t' read -r m n f; do
		while [ "$(jobs -rp | wc -l)" -ge 3 ]; do sleep 0.3; done
		part "$m" "$n" "$f" &
	done < "$W/parts"
	wait
	say "unit tests: $(cat "$R"/tests/*.log | grep -acE '^\[ +OK +\]') passed, $(cat "$R"/tests/*.log | grep -aE '^\[ +FAILED +\]' | grep -vE "$KNOWN" | sort -u | wc -l | tr -d ' ') failed"
}

# game <name> <seconds> <arguments>...: a picture of the screen before the end, log, dumps, the report of macOS
game() {
	local n=$1 t=$2 o=$R/$1 p s=$SECONDS rc k; shift 2
	mkdir -p "$o"; cd "$G"; rm -rf logs crashdumps cstrike_downloads/screenshots; touch "$W/begin"
	./cstrike_osx -game cstrike -noupdate -noservice -loglevel debug ${WINDOW--windowed -w 960 -h 540} "$@" > "$o/terminal.txt" 2>&1 & p=$!
	while kill -0 $p 2> /dev/null && [ $((SECONDS - s)) -lt $t ]; do
		sleep 1
		k=$((SECONDS - s)); [ $((k % 15)) -eq 12 ] && screencapture -x "$o/screen-$k.png" 2>> "$o/terminal.txt"
	done
	if kill -0 $p 2> /dev/null; then
		{ ps -axo pid,ppid,pcpu,rss,etime,command 2> /dev/null || ps -axo pid,ppid,pcpu,etime,command; } | grep "[c]strike_osx" > "$o/processes.txt"
		for k in $(awk '{ print $1 }' "$o/processes.txt"); do sample $k 1 -file "$o/sample-$k.txt" > /dev/null 2>&1; done
		kill $p; sleep 4; kill -9 $(ps -axo pid,command | awk '/[c]strike_osx/ { print $1 }') 2> /dev/null; rc="stopped by the check"
	fi
	wait $p 2> /dev/null; rc="${rc:-ended by itself, code $?}"
	[ -d crashdumps ] && sleep 6
	mkdir -p "$o/macos"; find ~/Library/Logs/DiagnosticReports /Library/Logs/DiagnosticReports -name "cstrike_osx*" -newer "$W/begin" -exec cp {} "$o/macos/" \; 2> /dev/null; rmdir "$o/macos" 2> /dev/null
	cp logs/goldclient.log "$o/game.log" 2> /dev/null; cp -R crashdumps "$o/" 2> /dev/null; cp -R cstrike_downloads/screenshots "$o/" 2> /dev/null; cp cstrike/logs/* "$o/" 2> /dev/null; rm -rf cstrike/logs
	cd "$HERE"
	say "$n: $((SECONDS - s)) s, $rc; dumps $(ls "$o"/crashdumps/*.dmp 2> /dev/null | wc -l | tr -d ' '), errors $(grep -acE ' Error ' "$o/game.log"), warnings $(grep -acE ' Warning ' "$o/game.log")"
	tr -d '\r' < "$o/game.log" | grep -aE "OpenGL context:| Error " | cut -c1-260 | head -6 | while read -r l; do say "    $l"; done
}

# The way of a player: a quarantined folder, start.command, its report on the desktop
player() {
	local o=$R/player p s=$SECONDS z; mkdir -p "$o"; rm -rf "$W/p"; cp -Rc "$G" "$W/p"; rm -rf "$W/p/logs" "$W/p/crashdumps"
	xattr -rw com.apple.quarantine "0083;00000000;Safari;" "$W/p"; spctl --assess --verbose=4 --type execute "$W/p/cstrike_osx" > "$o/gatekeeper.txt" 2>&1
	rm -f ~/Desktop/GoldClient-report-*.zip
	# In a window of Terminal, as a player does; the copy outside of the folder holds no quarantine
	printf '#!/bin/bash\nbash "%s/p/start.command"; touch "%s/p.end"\n' "$W" "$W" > "$W/run.command"; chmod +x "$W/run.command"; rm -f "$W/p.end"
	open -a Terminal "$W/run.command" > "$o/open.txt" 2>&1 || say "  Terminal not opened: $(head -1 "$o/open.txt")"
	for n in $(seq 60); do [ -d "$W/p/logs" ] && break; sleep 1; done; say "  Terminal: $(pgrep -lf MacOS/Terminal | head -1 | cut -c1-80), game after $n s"
	sleep 30; screencapture -x "$o/screen.png"
	for p in $(ps -axo pid,command | awk '/[c]strike_osx/ { print $1 }'); do sample $p 1 -file "$o/sample-$p.txt" > /dev/null 2>&1; done
	kill $(ps -axo pid,command | awk '/[c]strike_osx/ { print $1 }') 2> /dev/null
	# start.command waits for the report of macOS after a game that was killed
	for n in $(seq 80); do [ -f "$W/p.end" ] && break; sleep 1; done
	z=$(ls ~/Desktop/GoldClient-report-*.zip 2> /dev/null | head -1)
	[ -n "$z" ] && ditto -xk "$z" "$o/report"
	say "player: $((SECONDS - s)) s, report $([ -n "$z" ] && echo made || echo MISSING)"; grep -h "quarantined\|exit code" "$o/report/system.txt" 2> /dev/null | while read -r l; do say "    $l"; done
	rm -rf "$W/p"
}

# Race of a killed process with its exit flag, twenty times
again() {
	local i ok=0; cp "$B"/*.dylib "$W/tests/"; cp -R "$B/SDL2.framework" "$W/tests/" 2> /dev/null; cd "$W/tests"
	for i in $(seq 20); do limit 30 ./unittest -module apprun_test -filter 'AppHangWatch.AHangOutlives*' > "$R/again.$i.log" 2>&1 && ok=$((ok + 1)) && rm "$R/again.$i.log"; done; cd "$HERE"
	say "hang of a killed game: $ok of 20 passed"
}

# Mouse and keyboard of a player: a click into the window, an item of the menu, the console, a command
input() {
	local o=$R/input p; mkdir -p "$o"; clang -o "$W/input" input.c -framework ApplicationServices || return
	cd "$G"; rm -rf logs; ./cstrike_osx -game cstrike -noupdate -noservice -loglevel debug -windowed -w 960 -h 540 -console > "$o/terminal.txt" 2>&1 & p=$!
	sleep 14; screencapture -x "$o/1-before.png"; "$W/input" click 1000 560 >> "$o/input.txt" 2>&1; sleep 3; screencapture -x "$o/2-clicked.png"
	# Entry of the console, a command; Esc, the console key, a command again
	"$W/input" click 740 658; "$W/input" type "echo first line"; "$W/input" key 36; sleep 2; screencapture -x "$o/3-typed.png"
	"$W/input" key 53; sleep 2; screencapture -x "$o/4-escape.png"; "$W/input" key 50; sleep 2; screencapture -x "$o/5-grave.png"; "$W/input" type "echo second line"; "$W/input" key 36; sleep 2
	screencapture -x "$o/6-typed.png"; kill $p; sleep 3; kill -9 $(ps -axo pid,command | awk '/[c]strike_osx/ { print $1 }') 2> /dev/null; cp logs/goldclient.log "$o/game.log"; cd "$HERE"
	say "input: $(head -1 "$o/input.txt"), frames with focus $(grep -ac 'focus=1' "$o/game.log"), without $(grep -ac 'focus=0' "$o/game.log"), typed: $(grep -aoE '^(first|second) line' "$o/terminal.txt" | sort -u | tr '\n' ' ')"
}

# Time until macOS writes its own report of a crash
ips() {
	local s n; cd "$G"; rm -rf logs crashdumps; touch "$W/begin"; ./cstrike_osx -game cstrike -noupdate -noservice -windowed -w 960 -h 540 -nomessagebox +crash_test crash > /dev/null 2>&1 & 
	for n in $(seq 60); do [ -n "$(ls crashdumps/*.json 2> /dev/null)" ] && break; sleep 1; done; s=$SECONDS
	for n in $(seq 90); do [ -n "$(find ~/Library/Logs/DiagnosticReports /Library/Logs/DiagnosticReports -name "cstrike_osx*" -newer "$W/begin" 2> /dev/null)" ] && break; sleep 1; done
	say "report of macOS $((SECONDS - s)) s after the dump: $(find ~/Library/Logs/DiagnosticReports /Library/Logs/DiagnosticReports -name "cstrike_osx*" -newer "$W/begin" 2> /dev/null | head -2 | tr '\n' ' ')"
	mkdir -p "$R/ips"; find ~/Library/Logs/DiagnosticReports -name "cstrike_osx*" -exec cp {} "$R/ips/" \; ; ls -la ~/Library/Logs/DiagnosticReports > "$R/ips/list.txt" 2>&1; cd "$HERE"
}

# A crash under start.command: its report holds the dump and the report of macOS
crashed() {
	local o=$R/crashed s=$SECONDS z; mkdir -p "$o"; rm -rf "$W/p"; cp -Rc "$G" "$W/p"; rm -rf "$W/p/logs" "$W/p/crashdumps" ~/Desktop/GoldClient-report-*.zip
	bash "$W/p/start.command" +crash_test crash < /dev/null > "$o/screen.txt" 2>&1
	z=$(ls ~/Desktop/GoldClient-report-*.zip 2> /dev/null | head -1); [ -n "$z" ] && ditto -xk "$z" "$o/report"
	say "crash under start.command: $((SECONDS - s)) s, archive $(du -k "$z" 2> /dev/null | cut -f1) KB, dumps $(ls "$o"/report/crashdumps/*.dmp 2> /dev/null | wc -l | tr -d ' '), reports of macOS $(ls "$o"/report/macos/ 2> /dev/null | wc -l | tr -d ' '), can be started by itself: $([ -x "$W/p/cstrike_osx" ] && echo yes || echo no)"
	rm -rf "$W/p"
}

# Message of the day in the game: a page of a server, a text of the server, a server that does not answer. Clicks of a player, what the page saw
motd() {
	local o=$R/motd p s k n; mkdir -p "$o"; clang -o "$W/input" input.c -framework ApplicationServices || return
	python3 pages.py 8080 > "$o/server.txt" 2>&1 & s=$!
	printf 'http://127.0.0.1:8080/' > "$G/cstrike/motd_url.txt"; printf 'http://127.0.0.1:81/' > "$G/cstrike/motd_none.txt"
	printf '<html><body bgcolor=#222222><font color=#ffa000><h1>Rules of the server</h1>Text of the server<br><iframe src="http://127.0.0.1:8080/second" width=400 height=150></iframe></body></html>' > "$G/cstrike/motd_text.txt"
	for k in ${MOTD:-url}; do
		cd "$G"; rm -rf logs; ./cstrike_osx -game cstrike -noupdate -noservice -loglevel debug -windowed -w 1280 -h 720 $RENDER -maxplayers 2 +sv_lan 1 +motdfile motd_$k.txt +map de_dust2 > "$o/$k-terminal.txt" 2>&1 & p=$!
		for n in $(seq 40); do grep -aq "HTML:\|webhelper" logs/goldclient.log 2> /dev/null && [ $n -gt 12 ] && break; sleep 1; done; sleep 6; screencapture -x "$o/$k-1.png"
		[ $k = url ] && while read -r n x y t; do echo "== $n" >> "$o/server.txt"; "$W/input" $x $y $t >> "$o/input.txt" 2>&1; sleep 1.5; screencapture -x "$o/url-$n.png"; done < "$HERE/clicks"
		{ ps -axo pid,ppid,pcpu,rss,command | grep -iE "[w]ebhelper|[c]strike_osx|[W]ebKit"; } > "$o/$k-processes.txt"
		kill $p; sleep 4; kill -9 $(ps -axo pid,command | awk '/[c]strike_osx/ { print $1 }') 2> /dev/null; sleep 2; cp logs/goldclient.log "$o/$k.log"; find . -name cef.log -exec cp {} "$o/$k-helper.log" \;
		say "motd $k: helpers after the game $(pgrep -x webhelper | wc -l | tr -d ' ')"; tr -d '\r' < "$o/$k.log" | grep -aE "HTML|webhelper| Error " | cut -c1-200 | head -8 | while read -r l; do say "    $l"; done
	done
	kill $s; cd "$HERE"; grep -aE "PAGE|==" "$o/server.txt" | cut -c1-160 | head -60 | while read -r l; do say "    $l"; done
	cp ~/Library/Logs/DiagnosticReports/webhelper* "$o/" 2> /dev/null
}

# The window shown, covered by another one, shown again, minimized: frames that took long in each of the states
window() {
	local o=$R/window-$1 p b; mkdir -p "$o"; clang -o "$W/input" input.c -framework ApplicationServices; clang -o "$W/cover" cover.m -framework Cocoa || return
	cd "$G"; rm -rf logs
	./cstrike_osx -game cstrike -noupdate -noservice -loglevel debug -windowed -w 960 -h 540 -$1 -maxplayers 2 +cl_disablehtmlmotd 1 +sv_lan 1 +map de_dust2 > "$o/terminal.txt" 2>&1 & p=$!
	state() {
		b=$(($(wc -l < logs/goldclient.log) + 1)); sleep 6; screencapture -x "$o/$2.png"
		say "$1 $2: long frames $(tail -n +$b logs/goldclient.log | grep -ac "frame: long"), over 400 ms $(tail -n +$b logs/goldclient.log | tr -d '\r' | grep -aoE "frame: long ms=[0-9]+" | grep -cE "=([4-9][0-9]{2}|[0-9]{4,})$"), processor $(ps -o %cpu= -p $(pgrep -x cstrike_osx | tail -1))"
	}
	sleep 26; "$W/input" click 960 600 > /dev/null; sleep 2; state $1 shown
	"$W/cover" 10 & sleep 2; state $1 covered; sleep 4
	"$W/input" click 960 600 > /dev/null; sleep 1; state $1 shown-again
	"$W/input" command 46 > /dev/null; sleep 3; state $1 minimized
	kill $p; sleep 3; kill -9 $(ps -axo pid,command | awk '/[c]strike_osx/ { print $1 }') 2> /dev/null; cp logs/goldclient.log "$o/game.log"; cd "$HERE"
}

system > "$R/system.txt" 2>&1
say "$(sw_vers -productVersion) $(sysctl -n machdep.cpu.brand_string), $(sysctl -n hw.ncpu) cores, page $(sysctl -n hw.pagesize), session $(launchctl managername)"
# File beside the script: the steps of a short run
[ -s steps ] && STEPS=$(cat steps)
for step in ${STEPS:-load units again input menu map faults full crashed player}; do
	case $step in
	load) load ;;
	units) units ;;
	again) again ;;
	input) input ;;
	crashed) crashed ;;
	ips) ips ;;
	motd) motd ;;
	mtltest)
		mkdir -p "$R/tests"; cp "$B"/*.dylib "$W/tests/"; cp -R "$B/SDL2.framework" "$W/tests/"
		export MTL_DEBUG_LAYER=1 MTL_DEBUG_LAYER_ERROR_MODE=nslog; part shaderapi_mtl_test mtl-checked '*'; unset MTL_DEBUG_LAYER MTL_DEBUG_LAYER_ERROR_MODE
		part shaderapi_mtl_test mtl '*'; grep -ahE "TESTING|error|Error|FAILED" "$R/tests/mtl.log" | head -20 | while read -r l; do say "    $l"; done ;;
	more)
		WINDOW=-fullscreen game full-metal 45 -metal -maxplayers 20 +cl_disablehtmlmotd 1 +sv_lan 1 +sv_cheats 1 +map de_dust2 +exec player.cfg ;;
	modes)
		export MTL_DEBUG_LAYER=1 MTL_DEBUG_LAYER_ERROR_MODE=nslog
		[ -n "$RENDERERS" ] && { game modes-$RENDERERS 90 -$RENDERERS -maxplayers 12 +cl_disablehtmlmotd 1 +sv_lan 1 +sv_cheats 1 +exec modes.cfg; continue; }
		game modes-metal 90 -metal -mtl_shadercheck -maxplayers 12 +cl_disablehtmlmotd 1 +sv_lan 1 +sv_cheats 1 +exec modes.cfg
		unset MTL_DEBUG_LAYER MTL_DEBUG_LAYER_ERROR_MODE
		tr -d '\r' < "$R/modes-metal/game.log" | grep -aE "shader check|shader coverage" | cut -c1-200 | while read -r l; do say "    $l"; done
		grep -avE "unused binding|without draw" "$R/modes-metal/terminal.txt" | grep -aE "Validation|failed assertion" | sed -E 's/^.*\] //' | sort | uniq -c | head -8 | while read -r l; do say "    $l"; done ;;
	soak)
		mkdir -p "$R/soak"; cd "$G"; rm -rf logs
		./cstrike_osx -game cstrike -noupdate -noservice -windowed -w 960 -h 540 -metal -maxplayers 20 +cl_disablehtmlmotd 1 +sv_lan 1 +map de_dust2 > "$R/soak/terminal.txt" 2>&1 & p=$!
		sleep 40; k=$(pgrep -x cstrike_osx | tail -1)
		for i in $(seq 9); do say "    soak: $((i * 30 + 10)) s, resident $(($(ps -o rss= -p $k) / 1024)) MB, $(footprint -p $k 2> /dev/null | grep -iE "phys_footprint:|IOAccelerator|IOSurface" | tr -s ' ' | tr '\n' ';' | cut -c1-200)"; sleep 30; done
		leaks $k 2> /dev/null | grep -E "leaks for|ROOT|MTL|AGX" | head -12 >> "$R/soak/leaks.txt"; say "    $(head -1 "$R/soak/leaks.txt")"
		kill $p; sleep 3; kill -9 $k 2> /dev/null; cp logs/goldclient.log "$R/soak/game.log"; cd "$HERE" ;;
	movie)
		for k in metal; do
			game movie-$k 60 -$k -maxplayers 2 +cl_disablehtmlmotd 1 +sv_lan 1 +exec movie.cfg
			mkdir -p "$R/movie-$k/frames"; n=$(find "$G" -name "0*.bmp" | wc -l | tr -d ' '); i=0
			for f in $(find "$G" -name "0*.bmp" | sort | awk 'NR % 8 == 1' | head -4); do i=$((i + 1)); sips -s format png "$f" --out "$R/movie-$k/frames/$i.png" > /dev/null 2>&1; done
			say "    frames of the movie: $n"; find "$G" -name "0*.bmp" -delete
		done ;;
	window) for k in ${RENDERERS:-metal gl31}; do window $k; done ;;
	stills)
		for k in ${RENDERERS:-metal}; do
			game stills-$k 330 -$k -maxplayers 2 +cl_disablehtmlmotd 1 +sv_lan 1 +sv_cheats 1 +exec stills.cfg
			(cd "$R/stills-$k/screenshots" && for f in *.tga; do sips -s format png "$f" --out "${f%.tga}.png" > /dev/null 2>&1 && rm "$f"; done)
		done ;;
	mtl)
		game menu-mtl 28 -metal
		game map-mtl 62 -metal -maxplayers 20 +cl_disablehtmlmotd 1 +sv_lan 1 +sv_cheats 1 +map de_dust2 +exec player.cfg
		export MTL_DEBUG_LAYER=1 MTL_DEBUG_LAYER_ERROR_MODE=nslog MTL_DEBUG_LAYER_WARNING_MODE=nslog
		game map-mtl-checked 75 -metal -maxplayers 20 +cl_disablehtmlmotd 1 +sv_lan 1 +sv_cheats 1 +map de_dust2 +exec player.cfg
		unset MTL_DEBUG_LAYER MTL_DEBUG_LAYER_ERROR_MODE MTL_DEBUG_LAYER_WARNING_MODE ;;
	passes)
		game passes-metal 75 -metal -maxplayers 20 +cl_disablehtmlmotd 1 +sv_lan 1 +sv_cheats 1 +map de_dust2 +exec player.cfg
		tr -d '\r' < "$R/passes-metal/game.log" | grep -a "probe:" | cut -c1-420 | while read -r l; do say "    $l"; done ;;
	first)
		game first-menu 25 -metal
		game first-map 75 -metal -maxplayers 20 +cl_disablehtmlmotd 1 +sv_lan 1 +sv_cheats 1 +map de_dust2 +exec player.cfg
		game first-modes 90 -metal -maxplayers 12 +cl_disablehtmlmotd 1 +sv_lan 1 +sv_cheats 1 +exec modes.cfg
		for k in menu map modes; do say "  first-$k"; tr -d '\r' < "$R/first-$k/game.log" | grep -a "probe:" | cut -c1-220 | sort -k5 | uniq -c -f4 | tail -12 | while read -r l; do say "    $l"; done; done ;;
	starts)
		# Many starts of a map in a row: a fault of the GPU is rare
		mkdir -p "$R/starts"; cd "$G"; n=0
		for i in $(seq ${STARTS:-14}); do
			rm -rf logs; ./cstrike_osx -game cstrike -noupdate -noservice -loglevel debug -windowed -w 960 -h 540 -metal -maxplayers 12 +cl_disablehtmlmotd 1 +sv_lan 1 +map de_dust2 > /dev/null 2>&1 & p=$!
			sleep 17; kill $p; sleep 2; kill -9 $(ps -axo pid,command | awk '/[c]strike_osx/ { print $1 }') 2> /dev/null; sleep 1; cp logs/goldclient.log "$R/starts/$i.log"
			grep -aq "not finished by the GPU" "$R/starts/$i.log" && n=$((n + 1)); grep -aq "shader world" "$R/starts/$i.log" || say "    start $i: the map was not drawn"
		done; cd "$HERE"; say "starts of a map: ${STARTS:-14}, faults of the GPU in $n" ;;
	drawables)
		for v in "1 2" "1 3" "0 2" "0 3"; do set -- $v; export GC_DRAWABLES=$2
			game sync$1-buffers$2-menu 24 -metal +gl_vsync $1
			game sync$1-buffers$2-map 34 -metal -maxplayers 2 +cl_disablehtmlmotd 1 +sv_lan 1 +gl_vsync $1 +map de_dust2
			for k in menu map; do tr -d '\r' < "$R/sync$1-buffers$2-$k/game.log" | grep -a "probe:.*frames a second" | tail -3 | sed "s/^.*probe:/sync $1, $2 buffers, $k:/" | while read -r l; do say "    $l"; done; done
		done; unset GC_DRAWABLES ;;
	bans)
		# Ban systems in the game: a frame in the text of the server and a page by its address, the game killed 1.5 s after the page, a new start
		o=$R/bans; mkdir -p "$o"; python3 cookies.py 8080 > "$o/server.txt" 2>&1 & s=$!; rm -rf ~/Library/WebKit/live.goldclient.webhelper ~/Library/HTTPStorages/live.goldclient.webhelper*
		for k in 1 2; do printf '<html><body bgcolor=#222222><font color=#ffa000><h1>Rules of the server</h1><iframe src="http://127.0.0.1:8080/frame?step=%s" width=500 height=200></iframe></body></html>' $k > "$G/cstrike/motd_frame$k.txt"; done
		printf 'http://localhost:8080/ban?bid=7' > "$G/cstrike/motd_ban.txt"; printf 'http://localhost:8080/view' > "$G/cstrike/motd_view.txt"
		for k in frame1 frame2 ban view; do
			echo "#### $k" >> "$o/server.txt"; b=$(grep -c PAGE "$o/server.txt"); cd "$G"; rm -rf logs
			./cstrike_osx -game cstrike -noupdate -noservice -loglevel debug -windowed -w 960 -h 540 -maxplayers 2 +sv_lan 1 +motdfile motd_$k.txt +map de_dust2 > "$o/$k-terminal.txt" 2>&1 & p=$!
			for n in $(seq 300); do [ "$(grep -c PAGE "$o/server.txt")" -gt $b ] && break; sleep 0.2; done; sleep 1.5; screencapture -x "$o/$k.png"
			kill -9 $(ps -axo pid,command | awk '/[c]strike_osx/ { print $1 }') 2> /dev/null; for n in $(seq 50); do pgrep -x webhelper > /dev/null || break; sleep 0.2; done; cp logs/goldclient.log "$o/$k.log"; cd "$HERE"
		done; kill $s; grep -vE "favicon" "$o/server.txt" | while read -r l; do say "    $l"; done ;;
	hangkill)
		# A hung game killed alone: what the launcher does then
		o=$R/hangkill; mkdir -p "$o"; cd "$G"; rm -rf logs crashdumps; printf 'alias w5 "wait;wait;wait;wait;wait"\nalias w20 "w5;w5;w5;w5"\nw20\nw20\ncrash_test hang 120\n' > cstrike/hang2.cfg
		./cstrike_osx -game cstrike -noupdate -noservice -diagnostics -loglevel debug -windowed -w 960 -h 540 -nomessagebox +exec hang2.cfg > "$o/terminal.txt" 2>&1 & p=$!
		for n in $(seq 60); do grep -aq 'dump held' logs/goldclient.log 2> /dev/null && break; sleep 1; done
		look() { say "    $1:"; ps -axo pid,ppid,pgid,stat,etime,command | grep "[c]strike_osx" | cut -c1-90 | while read -r l; do say "      $l"; done; }
		look before; c=$(ps -axo pid=,ppid= | awk -v p=$p '$2 == p { print $1 }' | tail -1); say "    launcher $p, game $c"; kill -9 $c; say "    kill: $?"; sleep 1; look "a second later"; sample $p 1 -file "$o/launcher.txt" > /dev/null 2>&1; sleep 6; look "seven seconds later"
		cp logs/goldclient.log "$o/game.log"; cp -R crashdumps "$o/"; tr -d '\r' < logs/goldclient.log | grep -aE "Startup|CrashDump" | tail -4 | cut -c1-200 | while read -r l; do say "    $l"; done; kill -9 $p $c 2> /dev/null; cd "$HERE"
		sed -n '/Call graph/,/Total number/p' "$o/launcher.txt" | head -60 | while IFS= read -r l; do say "$l"; done ;;
	radar) for k in metal gl31; do game radar-$k 90 -$k -maxplayers 12 +cl_disablehtmlmotd 1 +sv_lan 1 +sv_cheats 1 +exec radar.cfg; done ;;
	motdmetal) RENDER=-metal motd ;;
	nogl)
		# A system without OpenGL: the engine names a file that is not there, and SDL looks for another one
		gl=/System/Library/Frameworks/OpenGL.framework/Versions/A/OpenGL; h=$(find "$G/bin" -name hw.dylib); cp "$h" "$W/hw.keep"
		install_name_tool -change $gl /nowhere/OpenGL "$h" 2>&1 | grep -v "invalidate" ; codesign -f -s - "$h" 2> /dev/null; say "  engine asks for: $(otool -L "$h" | grep -i opengl | tr -s ' \t' ' ')"
		export SDL_OPENGL_LIBRARY=/nowhere/OpenGL
		game nogl-metal 45 -metal -maxplayers 8 +cl_disablehtmlmotd 1 +sv_lan 1 +map de_dust2
		vmmap $(cat "$R/nogl-metal/processes.txt" | awk '{ print $1 }' | tail -1) > /dev/null 2>&1; say "  OpenGL among the images of the sample: $(cat "$R"/nogl-metal/sample-*.txt | grep -c "OpenGL.framework")"
		game nogl-default 25
		unset SDL_OPENGL_LIBRARY; for k in metal default; do tr -d '\r' < "$R/nogl-$k/game.log" | grep -aE "renderer|OpenGL|mtl: mode| Error " | cut -c1-230 | head -14 | while read -r l; do say "    $l"; done; done
		mv "$W/hw.keep" "$h" ;;
	fatal) game fault-fatal 40 -nomessagebox +crash_test fatal ;;
	menu)
		game menu-default 28
		game menu-gl31 20 -gl31 ;;
	map)
		game map-gl31 62 -gl31 -maxplayers 20 +cl_disablehtmlmotd 1 +sv_lan 1 +sv_cheats 1 +map de_dust2 +exec player.cfg
		game map-gl21 48 -gl21 -maxplayers 20 +cl_disablehtmlmotd 1 +sv_lan 1 +sv_cheats 1 +map de_dust2 +exec player.cfg ;;
	full) WINDOW=-fullscreen game map-full 40 -gl31 -maxplayers 20 +cl_disablehtmlmotd 1 +sv_lan 1 +sv_cheats 1 +map de_dust2 +exec player.cfg ;;
	player) player ;;
	faults)
		for k in crash fatal oom; do game fault-$k 40 -nomessagebox +crash_test $k; done
		game fault-hang 100 +exec hang.cfg ;;
	esac
done
say "done in $SECONDS s"
