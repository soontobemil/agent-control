#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
test -f .build/host.o || { echo "Run ./build.sh first"; exit 1; }
swiftc -swift-version 5 -parse-as-library -module-cache-path .build/modules -import-objc-header Sources/Host.h Sources/{Ask,AskPanel,Ollama,Aside,SessionDeletion,Controls,Design,SystemUsage,Hierarchy,Icons,Inspector,Pages,Sampler,Store}.swift Tests/Preview.swift .build/host.o -lsqlite3 -o .build/preview
.build/preview "${1:-.build/Projects.png}" -interfaceLanguage en -hierarchy YES -zoomPercent 100 "${@:2}"
