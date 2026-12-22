#!/usr/bin/env bash
set -euo pipefail
qsb_bin="${QSB:-/usr/lib/qt6/bin/qsb}"
for effect_dir in effects/*; do
    "$qsb_bin" --glsl '100 es,120,150' --hlsl 50 --msl 12 -o "$effect_dir/effect.frag.qsb" "$effect_dir/effect.frag"
    cp "$effect_dir/effect.frag" "$effect_dir/compiled-source.frag"
done

"$qsb_bin" --glsl '100 es,120,150' --hlsl 50 --msl 12 -o transitions/blend.frag.qsb transitions/blend.frag
