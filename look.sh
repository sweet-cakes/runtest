#!/bin/bash
# arm64 build read by the tools of Apple, no Apple Silicon needed: signatures, structure, symbols of the system, unpacking
mkdir -p report w; exec 2>&1
URL="https://github.com/$GITHUB_REPOSITORY/releases/download/build"
echo "$(sw_vers -productVersion) $(uname -m), $(xcodebuild -version | tr '\n' ' '), SDK $(xcrun --show-sdk-version)"
curl -fsSL "$URL/game-arm64.tar.xz" | tar -xJf - -C w || exit 1
find w -type f -size +4k -print0 | xargs -0 file | grep "Mach-O" | grep -v "(for architecture" | sed 's/:  *Mach-O.*//; s/: Mach-O.*//' | sort -u > files
echo "files: $(wc -l < files | tr -d ' ')"

bad=0; while read -r f; do codesign --verify --strict --verbose=2 "$f" > sig.txt 2>&1 || { bad=$((bad + 1)); echo "  signature of $f: $(tail -2 sig.txt | tr '\n' ' ')"; }; done < files; echo "signatures refused: $bad"
bad=0; while read -r f; do xcrun dyld_info -arch arm64 -validate_only "$f" > val.txt 2>&1; [ $? = 0 ] && ! grep -qiE "error|malformed|invalid|must|not " val.txt || { bad=$((bad + 1)); echo "  structure of $f: $(head -3 val.txt | tr '\n' ' ')"; }; done < files; echo "structure refused: $bad"
while read -r f; do xcrun vtool -arch arm64 -show-build "$f" 2>/dev/null | awk '/platform|minos|sdk/ { printf "%s %s ", $1, $2 } END { print "" }'; done < files | sort | uniq -c | sort -rn | head -8

# Every import with the library it is expected in
while read -r f; do xcrun nm -arch arm64 -m -u "$f" 2>/dev/null | grep "(from " | sed -E 's/^ *\(undefined\) *//; s/^(weak )?(private )?external /\1/'; done < files | sort -u > imports.txt
echo "imports: $(wc -l < imports.txt | tr -d ' ')"
sed -E 's/.*\(from ([^)]*)\).*/\1/' imports.txt | sort | uniq -c | sort -rn > libs.txt
SDK=$(xcrun --show-sdk-path); args=(); : > refs.s; echo ".data" >> refs.s; echo ".p2align 3" >> refs.s; sys=0
while read -r n lib; do
	if [ -d "$SDK/System/Library/Frameworks/$lib.framework" ]; then args+=(-framework "$lib")
	elif [ -f "$SDK/usr/lib/$lib.tbd" ]; then args+=("$SDK/usr/lib/$lib.tbd")
	else echo "  own: $lib ($n)" >> own.txt; continue; fi
	sys=$((sys + n)); echo "  $lib: $n"
	grep -F "(from $lib)" imports.txt | sed -E 's/^weak //; s/ \(from .*//' | while read -r s; do echo ".quad \"$s\""; done >> refs.s
done < libs.txt
echo "imports of the system: $sys"; cat own.txt | tr '\n' ' '; echo
sort -u refs.s | grep quad > q.s; { echo ".data"; echo ".p2align 3"; cat q.s; } > refs.s
xcrun clang -arch arm64 -mmacosx-version-min=11.0 -dynamiclib -o refs.dylib refs.s "${args[@]}" > link.txt 2>&1; echo "link with the SDK of Apple: rc $?, $(wc -l < q.s | tr -d ' ') names"; grep -E '^ *"|error|Undefined' link.txt | head -60
cp imports.txt libs.txt link.txt files report/

# Archive of a player, unpacked by the program of the Finder
if curl -fsSL -o pack.zip "$URL/pack.zip"; then
	mkdir -p ~/Downloads/t && mv pack.zip ~/Downloads/t/ && cd ~/Downloads/t && xattr -w com.apple.quarantine "0081;$(printf %x $(date +%s));Safari;" pack.zip
	open -a "Archive Utility" pack.zip; for n in $(seq 30); do [ -d GoldClient ] && sleep 3 && break; sleep 1; done
	ls -laR . | head -60; echo "quarantined: $(xattr -r . | grep -c com.apple.quarantine)"
	for f in GoldClient/cstrike_osx GoldClient/bin/arm64/*; do codesign --verify --strict "$f" 2>&1; done | head; spctl -a -vv GoldClient/cstrike_osx 2>&1 | head -3
	bash GoldClient/start.command < /dev/null; echo "start.command: rc $?"
fi
