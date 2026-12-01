#!/usr/bin/env bash
set -euo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$root"
export MAVEN_OPTS="${MAVEN_OPTS:--Xmx384m -XX:MaxMetaspaceSize=192m -XX:ReservedCodeCacheSize=64m}"
bash usuarios/mvnw --batch-mode -f pom.xml verify
if [[ "${1:-}" == "--e2e" ]]; then
 java -Xmx96m -XX:MaxMetaspaceSize=128m -XX:ReservedCodeCacheSize=32m scripts/verification/EndToEnd.java "$root"
fi
