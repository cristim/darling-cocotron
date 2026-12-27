#!/bin/bash
# CI proof only: installs an emoji and a symbol font (SIL OFL) on the host side of the throwaway test container
d=/Volumes/SystemRoot/usr/share/fonts/ci-proof
mkdir -p $d || exit 1
for u in https://raw.githubusercontent.com/googlefonts/noto-emoji/v2020-09-16-unicode13_1/fonts/NotoColorEmoji.ttf https://raw.githubusercontent.com/notofonts/notofonts.github.io/main/fonts/NotoSansSymbols2/hinted/ttf/NotoSansSymbols2-Regular.ttf; do
  f=$d/${u##*/}; [ -s $f ] || curl -fsSL --max-time 80 -o $f "$u" || { echo "FAIL download $u"; exit 1; }
done
ls -l $d; [ $(stat -f %z $d/NotoColorEmoji.ttf) -gt 5000000 ] && echo PASS
