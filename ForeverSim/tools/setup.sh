#!/bin/sh
# Fetches and builds the two engines the addon's tables are made from:
#   the MythicSim Forever engine (Rust), which the tables are generated with, and
#   WoWSims Forever (Go), whose defaults the standard characters follow.
# Usage: tools/setup.sh [folder]     (default ~/ref; a second run only fetches what is new)
# Needs git, cargo, go, node and unzip. Takes about 15 minutes the first time.
set -e
REF=${1:-$HOME/ref}
HERE=$(cd "$(dirname "$0")" && pwd)
mkdir -p "$REF"
cd "$REF"

if [ -d mythicsim-forever-engine/.git ]; then
  (cd mythicsim-forever-engine && git checkout -q -- data/consumables.jsonl && git pull -q --ff-only)
else
  git clone -q --depth 1 https://github.com/sage3648/mythicsim-forever-engine
fi
if [ -d wowsims-forever/.git ]; then
  (cd wowsims-forever && git pull -q --ff-only)
else
  git clone -q --depth 1 https://github.com/wowsims/forever wowsims-forever
fi

# WoWSims: its Go code is generated from the .proto files, then the command line sim is built
if [ ! -x "$REF/protoc/bin/protoc" ]; then
  mkdir -p "$REF/protoc"
  curl -fsSL -o "$REF/protoc/p.zip" https://github.com/protocolbuffers/protobuf/releases/download/v28.3/protoc-28.3-linux-x86_64.zip
  (cd "$REF/protoc" && unzip -qo p.zip)
fi
export PATH="$REF/protoc/bin:$(go env GOPATH)/bin:$PATH"
command -v protoc-gen-go > /dev/null || go install google.golang.org/protobuf/cmd/protoc-gen-go@latest
(
  cd wowsims-forever
  rm -f sim/core/proto/*.pb.go
  make -s sim/core/proto/api.pb.go
  mkdir -p bin cmd/statdump
  cp "$HERE/statdump/main.go" cmd/statdump/main.go
  go build --tags=with_db -o bin/wowsimcli ./cmd/wowsimcli
  go build --tags=with_db -o bin/statdump ./cmd/statdump
)

# The reference engine: WoWSims' newer foods are added to its data first (tools/wowsims_data.py)
ENGINE="$REF/mythicsim-forever-engine" WOWSIMS="$REF/wowsims-forever" python3 "$HERE/wowsims_data.py"
(cd mythicsim-forever-engine && cargo build --release -q)

# The spec defaults that WoWSims keeps in TypeScript are read out with esbuild
mkdir -p "$REF/wsdump"
(cd "$REF/wsdump" && [ -d node_modules/esbuild ] || npm install --silent --no-audit --no-fund esbuild)
echo "engines ready in $REF"
