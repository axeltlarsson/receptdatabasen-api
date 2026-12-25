#!/bin/sh

# https://guide.elm-lang.org/optimization/asset_size.html

set -e

elm make --optimize --output=elm.js "$@"

terser elm.js --mangle --output elm-output.js \
  --compress 'pure_funcs=[F2,F3,F4,F5,F6,F7,F8,F9,A2,A3,A4,A5,A6,A7,A8,A9],pure_getters,keep_fargs=false,unsafe_comps,unsafe'
