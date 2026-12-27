#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
deps="${1:?Pass a node_modules folder containing next, react and react-dom}"
test -f "$deps/next/dist/bin/next"
tmp=$(mktemp -d /private/tmp/agent-control-test.XXXXXXXX)
pid=""
finish(){
 if [[ -n "$pid" ]]; then kill "$pid" 2>/dev/null || true; wait "$pid" || true; fi
 test -f "$tmp/next.log" && tail -10 "$tmp/next.log"
 if [[ "$tmp" == /private/tmp/agent-control-test.* ]]; then rm -rf -- "$tmp"; fi
}
trap finish EXIT
mkdir -p .build/modules "$tmp/pages" "$tmp/node_modules"
clang -O2 -c Sources/Host.c -o .build/host.o
swiftc -swift-version 5 -parse-as-library -module-cache-path .build/modules -import-objc-header Sources/Host.h Sources/{Ask,AskPanel,Ollama,Aside,SessionDeletion,Controls,Design,SystemUsage,Hierarchy,Icons,Inspector,Pages,Store,Sampler}.swift Tests/ControlTests.swift .build/host.o -lsqlite3 -o .build/control-test
for lib in next react react-dom; do ln -s "$deps/$lib" "$tmp/node_modules/$lib"; done
echo '{"name":"ac-disposable","version":"0.0.1","scripts":{"test":"node -e \"console.log(123)\"","build":"echo ok"}}' >"$tmp/package.json"
echo 'module.exports = {}' > "$tmp/next.config.js"
echo 'export default function Page(){return <p>Test</p>}' >"$tmp/pages/index.js"
port=$(/usr/bin/python3 -B -c 'import socket;s=socket.socket();s.bind(("127.0.0.1",0));print(s.getsockname()[1]);s.close()')
(cd "$tmp"; export NEXT_TELEMETRY_DISABLED=1; exec node node_modules/next/dist/bin/next dev --webpack -H 127.0.0.1 -p "$port") >"$tmp/next.log" 2>&1 &
pid=$!
for i in {1..35}; do grep -iq 'ready in' "$tmp/next.log" && break; sleep 1; done
sleep 2
.build/control-test "$tmp" "$pid"
