#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd -P)"

# Names exported by the include; declared here so ShellCheck sees them.
declare OSD_OS

# shellcheck disable=SC1091
source "${SCRIPT_DIR}/../src/os-detect.sh"

detect_os
printf 'OS: %s\n' "${OSD_OS}"
