#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d /private/tmp/agent-control-fake.XXXXXXXX)
trap 'if [[ "$tmp" == /private/tmp/agent-control-fake.* ]]; then rm -rf -- "$tmp"; fi' EXIT
cat > "$tmp/fake-docker" <<'STUB'
#!/bin/bash
set -eu
test "$1" = --context && test "$2" = desktop-linux || exit 4
shift 2
case "$1 $2" in
  "context inspect") echo unix:///tmp/fixture ;;
  "ps -a")
    printf 'id1\tidle\tpostgres:16\t127.0.0.1:5433->5432/tcp\trunning\t1 day ago\n'
    printf 'id2\tbusy\tpostgres:16\t\trunning\t1 day ago\n'
    printf 'id3\tstopped\tunused-looking\t\texited\t1 day ago\n'
    printf 'id4\tpaused\tpostgres:16\t\tpaused\t1 day ago\n' ;;
  "container inspect")
    printf 'id1\tsha256:pg\ttrue\nid2\tsha256:pg\ttrue\nid3\tsha256:old\tfalse\nid4\tsha256:pg\tfalse\n' ;;
  "image ls")
    printf 'sha256:pg\tpostgres:16\t300MB\nsha256:old\tunused-looking\t1GB\nsha256:ok\torphan\t100MB\n' ;;
  "exec -u")
    [[ "$3" == postgres && "$5" == psql && "$*" == *"SELECT count(*) FROM pg_stat_activity"* ]] || exit 6
    case "$4" in id1) echo 0 ;; id2) echo 2 ;; *) exit 8 ;; esac ;;
  "pause id1"|"unpause id4"|"image rm")
    if [[ "$1" == image && "$*" != 'image rm --no-prune sha256:ok' ]]; then exit 9; fi
    echo "$*" >> "$(dirname "$0")/actions" ;;
  *) exit 10 ;;
esac
STUB
chmod +x "$tmp/fake-docker"
# Compile the real parsing and action code against this private test double.
sed "s|\"/usr/local/bin/docker\"|\"$tmp/fake-docker\"|g" Sources/Controls.swift > "$tmp/Controls.swift"
grep -q "$tmp/fake-docker" "$tmp/Controls.swift"
if grep -q '/usr/local/bin/docker' "$tmp/Controls.swift"; then exit 1; fi
mkdir -p .build/modules
clang -O2 -c Sources/Host.c -o "$tmp/host.o"
swiftc -swift-version 5 -parse-as-library -module-cache-path .build/modules -import-objc-header Sources/Host.h Sources/Sampler.swift "$tmp/Controls.swift" Tests/DockerTests.swift "$tmp/host.o" -lsqlite3 -o "$tmp/run"
"$tmp/run"
diff -u <(printf 'pause id1\nunpause id4\nimage rm --no-prune sha256:ok\n') "$tmp/actions"
echo "PASS simulated Docker safeguards"
