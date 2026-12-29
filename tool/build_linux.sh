#!/bin/bash
# Builds the Linux installers in Docker, on a Mac or anything else with Docker
# and Flutter:
#
#   tool/build_linux.sh
#
# Options are passed on to `flutter build linux`. The first run downloads about
# 600 MB and keeps it in the Docker volume koda-linux-build.
set -euo pipefail
cd "$(dirname "$0")/.."
details=$(flutter --version --machine)
flutter_root=$(sed -n 's/.*"flutterRoot": *"\([^"]*\)".*/\1/p' <<< "$details")
flutter_version=$(sed -n 's/.*"frameworkVersion": *"\([^"]*\)".*/\1/p' <<< "$details")
mkdir -p build

docker build --platform linux/amd64 -t koda-linux-build linux/packaging

# Everything is copied out of the user's folders first: builds record the paths
# they were made in.
docker run --rm --platform linux/amd64 \
  -v koda-linux-build:/koda \
  -v "$flutter_root:/host/flutter:ro" \
  -v "$PWD:/host/koda:ro" \
  -v "$PWD/build:/host/build" \
  -e "FLUTTER_VERSION=$flutter_version" \
  koda-linux-build bash -euo pipefail -c '
    if [ "$(cat flutter/.koda-version 2>/dev/null)" != "$FLUTTER_VERSION" ]; then
      rm -rf flutter
      git clone --quiet --depth 1 --branch "$FLUTTER_VERSION" \
        file:///host/flutter flutter
      echo "$FLUTTER_VERSION" > flutter/.koda-version
    fi
    rm -rf app && mkdir app
    cd /host/koda
    git ls-files -coz --exclude-standard | tar -c --null -T - | tar -x -C /koda/app
    cd /koda/app
    flutter build linux --release "$@"
    linux/packaging/package.sh /host/build
  ' build "$@"
