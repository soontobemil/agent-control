#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .build/modules
cp -R Resources/ko.lproj .build/
clang -O2 -c Sources/Host.c -o .build/ask-host.o
swiftc -swift-version 5 -parse-as-library -whole-module-optimization -Onone -module-cache-path .build/modules \
    -import-objc-header Sources/Host.h \
    Sources/{Ask,AskPanel,Ollama,Aside,SessionDeletion,Controls,Design,SystemUsage,Hierarchy,Icons,Inspector,Pages,Sampler,Store}.swift \
    Tests/AskTests.swift .build/ask-host.o -lsqlite3 -o .build/ask-tests
.build/ask-tests "$@"
