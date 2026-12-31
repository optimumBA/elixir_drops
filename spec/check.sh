#!/bin/sh
set -eu

cd "$(dirname "$0")/.."
quint=quint/node_modules/.bin/quint

if [ ! -x "$quint" ]; then
  echo "Missing $quint; run: npm ci --prefix quint --ignore-scripts" >&2
  exit 1
fi

for feature in spec/features/*; do
  if ! grep -q '^[[:space:]]*Feature:' "$feature" || ! grep -q '^[[:space:]]*Scenario:' "$feature"; then
    echo "$feature needs a Feature line and a Scenario line" >&2
    exit 1
  fi
done

for model in spec/quint/*.qnt; do
  "$quint" typecheck "$model"
  "$quint" test "$model" --backend=rust
  "$quint" run "$model" --backend=rust --invariant=inv --seed=1009 --max-samples=500 --max-steps=100 --verbosity=1
done
