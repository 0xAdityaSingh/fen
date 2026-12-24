#!/bin/sh
# Renders the film again after a change. Needs only macOS and Python with numpy.
set -e; cd "$(dirname "$0")"
# The characters come straight from the app, with finer steps between poses and bigger pictures.
sed -n '/^struct Look/,/^}/p;/^extension Color/,/^}/p' ../../Sources/Fen.swift | (echo 'import SwiftUI'; cat) > /tmp/fen-Look.swift
sed -E -e '/let v = \[step/s/, [0-9]+\)/, 200)/g' -e '/let gx = v/s#/ [0-9]+#/ 200#g' -e '/yaw: -0.10/s#(v\[[0-9]\]) / [0-9]+#\1 / 200#g' -e 's/min\(pixels, 640\)/min(pixels, 3240)/' ../../Sources/Characters.swift > /tmp/fen-Characters.swift
swiftc -O -parse-as-library -target arm64-apple-macosx15.0 /tmp/fen-Look.swift /tmp/fen-Characters.swift film.swift -o /tmp/fenfilm
/tmp/fenfilm events events.json; python3 score.py events.json "Fen soundtrack.wav"
rm -f new.mp4 ../../docs/fen.mp4; /tmp/fenfilm video new.mp4 "Fen soundtrack.wav" 60; mv new.mp4 "../Fen film 4K.mp4"
/tmp/fenfilm video ../../docs/fen.mp4 "Fen soundtrack.wav" 30 1920 4   # for the website
avconvert --source "../Fen film 4K.mp4" --output "../Fen film HD.mp4" --preset Preset1920x1080 --replace
