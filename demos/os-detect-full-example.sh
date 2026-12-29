#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd -P)"

# Names exported by the include; declared here so ShellCheck sees them.
declare OSD_OS
declare OSD_DISTRIBUTION
declare OSD_NAME
declare OSD_CODENAME
declare OSD_RELEASE
declare OSD_VERSION
declare OSD_PLATFORM_VERSION
declare OSD_BASEDON
declare OSD_KERNEL
declare OSD_ARCH

# shellcheck disable=SC1091
source "${SCRIPT_DIR}/../src/os-detect.sh"

full_os_detect
printf '%-18s %s\n' "OS:" "${OSD_OS}"
printf '%-18s %s\n' "DISTRIBUTION:" "${OSD_DISTRIBUTION}"
printf '%-18s %s\n' "NAME:" "${OSD_NAME}"
printf '%-18s %s\n' "CODENAME:" "${OSD_CODENAME}"
printf '%-18s %s\n' "RELEASE:" "${OSD_RELEASE}"
printf '%-18s %s\n' "VERSION:" "${OSD_VERSION}"
printf '%-18s %s\n' "PLATFORM VERSION:" "${OSD_PLATFORM_VERSION}"
printf '%-18s %s\n' "BASEDON:" "${OSD_BASEDON}"
printf '%-18s %s\n' "KERNEL:" "${OSD_KERNEL}"
printf '%-18s %s\n' "ARCH:" "${OSD_ARCH}"
