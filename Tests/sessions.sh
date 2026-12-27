#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .build/modules
clang -O2 -c Sources/Host.c -o .build/host.o
swiftc -swift-version 5 -parse-as-library -module-cache-path .build/modules \
    -import-objc-header Sources/Host.h \
    Sources/{Ask,AskPanel,Ollama,Aside,SessionDeletion,Controls,Design,SystemUsage,Hierarchy,Icons,Inspector,Pages,Sampler,Store}.swift \
    Tests/{CodexDeletionTests,SessionDeletionTests,SystemUsageTests,HierarchyTests}.swift \
    .build/host.o -lsqlite3 -o .build/tree-tests
.build/tree-tests "$@"
