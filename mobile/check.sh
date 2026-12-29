#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
node shared/test-fixtures/personal.mjs
node shared/test-fixtures/personal-audio.mjs
mkdir -p mobile/dist/check
javac -d mobile/dist/check mobile/android/Transport.java shared/test-fixtures/TransportChecks.java
java -cp mobile/dist/check com.clicklive.personal.TransportChecks
