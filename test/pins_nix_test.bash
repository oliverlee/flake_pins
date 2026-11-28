#!/usr/bin/env bash
set -euo pipefail

# Tests private/pins.nix with the flake in testdata.

pins_nix="$PWD/$PINS_NIX"
export XDG_CACHE_HOME="$TEST_TMPDIR/cache"

function nix_eval
{
  nix --extra-experimental-features 'nix-command flakes' \
    eval --impure --raw --expr "$1"
}

# copies the flake to a directory without symlinks, which a `path:` flake needs
function copy_flake
{
  local dir
  dir="$(realpath "$(mktemp -d "$TEST_TMPDIR/flake.XXXXXX")")"
  cp -L "$(dirname "$FLAKE_NIX")"/{data.nix,flake.lock,flake.nix} "$dir"
  echo "$dir"
}

# prints the pinned store path of hello, or the error
function hello
{
  local pins=$1
  local dir=$2
  local files=${3:-'[ "data.nix" "flake.lock" "flake.nix" ]'}
  nix_eval "
    ((import $pins_nix).paths {
      pinsFile = \"$pins\";
      dir = \"$dir\";
      files = $files;
    }).hello.out" 2>&1 || true
}

function expect
{
  local name=$1
  local expected=$2
  local actual=$3
  if [[ "$actual" != *"$expected"* ]]; then
    echo "FAIL $name: expected '$expected' in:" >&2
    echo "$actual" >&2
    exit 1
  fi
  echo "PASS $name"
}

system=$(nix_eval builtins.currentSystem)
dir=$(copy_flake)
pins="$TEST_TMPDIR/pins.json"
nix_eval "builtins.toJSON ((import $pins_nix).generate {
  dir = \"$dir\";
  files = [ \"data.nix\" \"flake.lock\" \"flake.nix\" ];
})" > "$pins"

expect "pinned" \
  "/nix/store/00000000000000000000000000000000-hello-$system" \
  "$(hello "$pins" "$dir")"

changed=$(copy_flake)
echo "# changed" >> "$changed/data.nix"
expect "changed file" "ignoring stale" "$(hello "$pins" "$changed")"

renamed=$(copy_flake)
mv "$renamed/data.nix" "$renamed/renamed.nix"
expect "renamed file" "ignoring stale" \
  "$(hello "$pins" "$renamed" '[ "flake.lock" "flake.nix" "renamed.nix" ]')"

no_system="$TEST_TMPDIR/no-system.json"
nix_eval "
  let
    pins = builtins.fromJSON (builtins.readFile \"$pins\");
  in
  builtins.toJSON (pins // {
    paths = removeAttrs pins.paths [ builtins.currentSystem ];
  })" > "$no_system"
expect "no pins for this system" "has no pins for $system" \
  "$(hello "$no_system" "$dir")"
