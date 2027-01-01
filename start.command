#!/bin/bash
# First start on a Mac: quarantine off this folder, the game with the full log, then everything for the analysis in one
# archive on the desktop. Arguments go to the game
cd "$(dirname "$0")" || exit 1
DIR=$PWD
STAMP=$(date +%Y-%m-%d_%H-%M)
REPORT=$(mktemp -d "${TMPDIR:-/tmp}/goldclient.XXXXXX") || exit 1
OUT="$HOME/Desktop/GoldClient-report-$STAMP.zip"
[ -d "$HOME/Desktop" ] || OUT="$DIR/GoldClient-report-$STAMP.zip"

say() { printf '%s\n' "$*"; }
# The launcher and the game it starts
pids() { ps -axo pid,command | awk '/[c]strike_osx/ { print $1 }'; }
marked() { xattr -r "$DIR" 2>/dev/null | grep -c com.apple.quarantine; }

say "GoldClient, первый запуск на Mac"
say ""

# An Intel shell on Apple Silicon reports x86_64
if [ "$(uname -m)" != arm64 ] && [ "$(sysctl -n hw.optional.arm64 2>/dev/null)" != 1 ]; then
	say "Этой сборке нужен Mac с процессором Apple (M1 или новее), а здесь $(uname -m)."
	exit 1
fi

say "Собираю сведения о системе..."
{
	date
	sw_vers
	uname -a
	sysctl hw.model machdep.cpu.brand_string hw.memsize hw.ncpu sysctl.proc_translated
	system_profiler SPDisplaysDataType | grep -E "Chipset|Cores|Metal|Resolution|UI Looks|Retina|Main Display|Mirror"
	df -h "$DIR"
	say "folder: $DIR"
	ls -la "$DIR" "$DIR/bin/arm64"
	say "quarantined files before: $(marked)"
	xattr -dr com.apple.quarantine "$DIR"
	chmod +x cstrike_osx hl_osx hl.sh
	say "quarantined files after: $(marked)"
} > "$REPORT/system.txt" 2>&1

say "Запускаю игру в окне. Это окно не закрывайте."
say "Если игра зависнет, вернитесь сюда и нажмите Enter: скрипт запишет её состояние и закроет её."

BEGIN=$(date +%s)
touch "$REPORT/begin"
./cstrike_osx -game cstrike -noupdate -loglevel debug -windowed -w 1280 -h 720 "$@" > "$REPORT/terminal.txt" 2>&1 &
GAME=$!

while kill -0 $GAME 2>/dev/null; do
	# Without a terminal a read ends at once
	if [ ! -t 0 ]; then
		sleep 1
	elif read -r -t 1; then
		say "Записываю состояние, это секунд десять..."
		n=0
		for p in $(pids); do
			n=$((n + 1))
			sample "$p" 3 -file "$REPORT/hang-$n.txt" > /dev/null 2>&1
		done
		kill $(pids) 2>/dev/null
		sleep 3
		kill -9 $(pids) 2>/dev/null
	fi
done
wait $GAME 2>/dev/null
CODE=$?
say "exit code $CODE after $(($(date +%s) - BEGIN)) s" >> "$REPORT/system.txt"

# macOS writes its own report some seconds after a crash
if [ $CODE -ne 0 ] || [ -d crashdumps ]; then
	sleep 8
fi
mkdir "$REPORT/macos"
find "$HOME/Library/Logs/DiagnosticReports" -name "cstrike_osx*" -newer "$REPORT/begin" -exec cp {} "$REPORT/macos/" \; 2>/dev/null
rm "$REPORT/begin"
for d in logs crashdumps; do
	[ -d $d ] && cp -R $d "$REPORT/"
done

say ""
if (cd "$REPORT" && zip -qr "$OUT" .); then
	rm -rf "$REPORT"
	say "Готово. Пришлите этот файл: $OUT"
	open -R "$OUT" 2>/dev/null
else
	say "Архив собрать не вышло. Пришлите содержимое папки: $REPORT"
	open "$REPORT" 2>/dev/null
fi
