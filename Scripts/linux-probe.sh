#!/usr/bin/env bash
# Builds index-probe and Fixtures/Basic on Linux in Apple's container, then
# prints `index-probe summary` of the fixture's index store.
#
#     Scripts/linux-probe.sh [<swift image>]
#
# The image defaults to docker.io/library/swift:6.4.3-noble. The container is
# named deadwood-spike-probe-<pid>, gets 4 CPUs and 4 GB, reads a copy of this
# checkout (the checkout is mounted read-only), and is removed when it exits.

set -euo pipefail

image=${1:-docker.io/library/swift:6.4.3-noble}
root=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)

command -v container >/dev/null || { echo "linux-probe: needs Apple's container (brew install container)" >&2; exit 3; }
container system status >/dev/null 2>&1 || container system start --enable-kernel-install >&2

container run --rm --name "deadwood-spike-probe-$$" --cpus 4 --memory 4g \
    --mount "type=bind,source=$root,target=/src,readonly" \
    --entrypoint bash "$image" -c '
set -euo pipefail
mkdir -p /work
tar -C /src --exclude ./.build --exclude ./Fixtures/Basic/.build -cf - . | tar -C /work -xf -
cd /work
swift build -c release >&2
(cd Fixtures/Basic && swift build --build-tests >&2)
.build/release/index-probe summary Fixtures/Basic/.build/out
'
