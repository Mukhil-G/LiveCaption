#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
dir="$(mktemp -d)"
trap 'rm -f "$dir"/0[1-6].aiff; rmdir "$dir"' EXIT

say -o "$dir/01.aiff" 'Welcome to live captions. Today we are testing speech recognition on your Mac.'
say -v Karen -r 175 -o "$dir/02.aiff" 'Good morning. The train to Sydney leaves from platform three.'
say -v Aman -r 175 -o "$dir/03.aiff" 'Please send the report before the meeting starts tomorrow.'
say -v Moira -r 160 -o "$dir/04.aiff" 'Look at the sky. The clouds are moving very quickly.'
say -v Samantha -r 190 -o "$dir/05.aiff" 'This is a longer test of continuous speech. I want to make sure that you can follow every word as the conversation moves along without waiting for a long pause. [[slnc 1300]] Now we have a new sentence after the break.'
if [[ $# -gt 0 ]]; then
  afconvert -c 1 -f AIFF -d BEI16@16000 "$1" "$dir/06.aiff"
fi
HEX_BENCH_DIR="$dir" swift test --filter benchmark
