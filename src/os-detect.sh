#!/usr/bin/env bash

if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
    printf '%s\n' "os-detect.sh must be sourced" >&2
    exit 1
fi

if [[ "${OS_DETECT_LOADED-}" == "1" ]]; then
    return 0
fi

OS_DETECT_VERSION="0.1.0-rc1"

get_version()
{
    printf '%s\n' "${OS_DETECT_VERSION}"
}

os_detect_clean()
{
    local clean="$1"
    clean="${clean#"${clean%%[![:space:]]*}"}"
    clean="${clean%"${clean##*[![:space:]]}"}"
    clean="${clean#\"}"
    clean="${clean%\"}"
    clean="${clean#\'}"
    clean="${clean%\'}"
    printf '%s\n' "${clean}"
}

os_detect_etc()
{
    local name="$1"
    if [[ -n "${OS_DETECT_ROOT-}" ]]; then
        printf '%s\n' "${OS_DETECT_ROOT}/etc/${name}"
    else
        printf '%s\n' "/etc/${name}"
    fi
}

os_detect_require()
{
    local missing=0
    local cmd
    for cmd in uname awk; do
        if ! command -v "${cmd}" >/dev/null 2>&1; then
            printf 'Error: %s is not in your command path\n' "${cmd}" >&2
            missing=$((missing + 1))
        fi
    done
    if [[ "$(uname -s 2>/dev/null || true)" == "Darwin" ]] && ! command -v sw_vers >/dev/null 2>&1; then
        printf 'Error: sw_vers is not in your command path\n' >&2
        missing=$((missing + 1))
    fi
    if [[ "${missing}" -gt 0 ]]; then
        return 1
    fi
    return 0
}

if ! os_detect_require; then
    return 1
fi

os_detect_set()
{
    local name="$1"
    local value="$2"
    if [[ -n "${!name-}" ]]; then
        return 0
    fi
    printf -v "${name}" '%s' "${value}"
    readonly "${name?}"
    export "${name?}"
}

os_detect_or_unknown()
{
    local value="$1"
    if [[ -z "${value}" ]]; then
        printf '%s\n' "unknown"
        return 0
    fi
    printf '%s\n' "${value}"
}

os_detect_os_release_field()
{
    local key="$1"
    local file
    local value=""
    file="$(os_detect_etc os-release)"
    if [[ -z "${key}" || ! -f "${file}" ]]; then
        printf '%s\n' ""
        return 0
    fi
    value="$(awk -v key="${key}" '
        index($0, key "=") == 1 {
            print substr($0, length(key) + 2)
            exit
        }
    ' "${file}" 2>/dev/null || true)"
    value="$(os_detect_clean "${value}")"
    value="${value#"${value%%[![:space:]]*}"}"
    value="${value%"${value##*[![:space:]]}"}"
    printf '%s\n' "${value}"
}

os_detect_etc_line()
{
    local name="$1"
    local file
    local value=""
    file="$(os_detect_etc "${name}")"
    if [[ ! -f "${file}" ]]; then
        printf '%s\n' ""
        return 0
    fi
    value="$(awk 'NR == 1 { print; exit }' "${file}" 2>/dev/null || true)"
    value="$(os_detect_clean "${value}")"
    printf '%s\n' "${value}"
}

os_detect_lsb_field()
{
    local label="$1"
    local value=""
    if ! command -v lsb_release >/dev/null 2>&1; then
        printf '%s\n' ""
        return 0
    fi
    value="$(lsb_release -a 2>/dev/null | awk -F: -v label="${label}" '
        $1 == label {
            print $2
            exit
        }
    ' || true)"
    value="$(os_detect_clean "${value}")"
    printf '%s\n' "${value}"
}

os_detect_parenthetical()
{
    local value="$1"
    if [[ "${value}" == *"("*")" ]]; then
        value="${value#*(}"
        value="${value%%)*}"
        value="$(os_detect_clean "${value}")"
        printf '%s\n' "${value}"
        return 0
    fi
    printf '%s\n' ""
}

os_detect_redhat_distribution()
{
    local line="$1"
    line="${line%% release*}"
    line="$(os_detect_clean "${line}")"
    printf '%s\n' "${line}"
}

os_detect_redhat_release()
{
    local line="$1"
    local rest
    if [[ "${line}" != *"release "* ]]; then
        printf '%s\n' ""
        return 0
    fi
    rest="${line#*release }"
    rest="${rest%% *}"
    rest="$(os_detect_clean "${rest}")"
    printf '%s\n' "${rest}"
}

detect_os()
{
    local os
    if [[ -n "${OSD_OS-}" ]]; then
        return 0
    fi
    os="$(uname 2>/dev/null || true)"
    os="$(os_detect_clean "${os}")"
    os="$(os_detect_or_unknown "${os}")"
    if [[ "${os}" == "Darwin" ]]; then
        os="Mac OS"
    fi
    os_detect_set OSD_OS "${os}"
    return 0
}

detect_kernel()
{
    local kernel
    if [[ -n "${OSD_KERNEL-}" ]]; then
        return 0
    fi
    kernel="$(uname -r 2>/dev/null || true)"
    kernel="$(os_detect_clean "${kernel}")"
    kernel="$(os_detect_or_unknown "${kernel}")"
    os_detect_set OSD_KERNEL "${kernel}"
    return 0
}

detect_architecture()
{
    local arch
    if [[ -n "${OSD_ARCH-}" ]]; then
        return 0
    fi
    arch="$(uname -m 2>/dev/null || true)"
    arch="$(os_detect_clean "${arch}")"
    arch="$(os_detect_or_unknown "${arch}")"
    os_detect_set OSD_ARCH "${arch}"
    return 0
}

detect_distribution()
{
    local dist=""
    local redhat=""
    detect_os
    if [[ -n "${OSD_DISTRIBUTION-}" ]]; then
        return 0
    fi
    if [[ "${OSD_OS}" == "Mac OS" ]]; then
        os_detect_set OSD_DISTRIBUTION "macos"
        return 0
    fi
    dist="$(os_detect_os_release_field ID)"
    if [[ -z "${dist}" ]]; then
        dist="$(os_detect_lsb_field "Distributor ID")"
    fi
    if [[ -z "${dist}" ]]; then
        redhat="$(os_detect_etc_line redhat-release)"
        if [[ -n "${redhat}" ]]; then
            dist="$(os_detect_redhat_distribution "${redhat}")"
        fi
    fi
    dist="$(os_detect_or_unknown "${dist}")"
    os_detect_set OSD_DISTRIBUTION "${dist}"
    return 0
}

detect_name()
{
    local name
    detect_os
    if [[ -n "${OSD_NAME-}" ]]; then
        return 0
    fi
    if [[ "${OSD_OS}" == "Mac OS" ]]; then
        name="$(sw_vers -productName 2>/dev/null || true)"
        name="$(os_detect_clean "${name}")"
        name="$(os_detect_or_unknown "${name}")"
        os_detect_set OSD_NAME "${name}"
        return 0
    fi
    name="$(os_detect_os_release_field NAME)"
    name="$(os_detect_or_unknown "${name}")"
    os_detect_set OSD_NAME "${name}"
    return 0
}

detect_version()
{
    local version
    detect_os
    if [[ -n "${OSD_VERSION-}" ]]; then
        return 0
    fi
    if [[ "${OSD_OS}" == "Mac OS" ]]; then
        version="$(sw_vers -productVersion 2>/dev/null || true)"
        version="$(os_detect_clean "${version}")"
        version="$(os_detect_or_unknown "${version}")"
        os_detect_set OSD_VERSION "${version}"
        return 0
    fi
    version="$(os_detect_os_release_field VERSION_ID)"
    version="$(os_detect_or_unknown "${version}")"
    os_detect_set OSD_VERSION "${version}"
    return 0
}

detect_platform_version()
{
    local platform=""
    detect_os
    if [[ -n "${OSD_PLATFORM_VERSION-}" ]]; then
        return 0
    fi
    if [[ "${OSD_OS}" == "Mac OS" ]]; then
        os_detect_set OSD_PLATFORM_VERSION "unknown"
        return 0
    fi
    platform="$(os_detect_os_release_field PLATFORM_ID)"
    if [[ "${platform}" == *:* ]]; then
        platform="${platform#*:}"
    fi
    platform="$(os_detect_clean "${platform}")"
    if [[ "${platform}" =~ ^el([0-9]+)$ ]]; then
        platform="el-${BASH_REMATCH[1]}"
    fi
    platform="$(os_detect_or_unknown "${platform}")"
    os_detect_set OSD_PLATFORM_VERSION "${platform}"
    return 0
}

detect_release()
{
    local release
    local redhat=""
    detect_os
    if [[ -n "${OSD_RELEASE-}" ]]; then
        return 0
    fi
    if [[ "${OSD_OS}" == "Mac OS" ]]; then
        release="$(sw_vers -productVersion 2>/dev/null || true)"
        release="$(os_detect_clean "${release}")"
        release="$(os_detect_or_unknown "${release}")"
        os_detect_set OSD_RELEASE "${release}"
        return 0
    fi
    release="$(os_detect_os_release_field VERSION_ID)"
    if [[ -z "${release}" ]]; then
        release="$(os_detect_os_release_field VERSION)"
    fi
    if [[ -z "${release}" ]]; then
        release="$(os_detect_lsb_field "Release")"
    fi
    if [[ -z "${release}" ]]; then
        redhat="$(os_detect_etc_line redhat-release)"
        if [[ -n "${redhat}" ]]; then
            release="$(os_detect_redhat_release "${redhat}")"
        fi
    fi
    if [[ -z "${release}" ]]; then
        release="$(os_detect_etc_line debian_version)"
    fi
    release="$(os_detect_or_unknown "${release}")"
    os_detect_set OSD_RELEASE "${release}"
    return 0
}

detect_codename()
{
    local codename=""
    local version=""
    local redhat=""
    detect_os
    if [[ -n "${OSD_CODENAME-}" ]]; then
        return 0
    fi
    if [[ "${OSD_OS}" == "Mac OS" ]]; then
        os_detect_set OSD_CODENAME "unknown"
        return 0
    fi
    codename="$(os_detect_os_release_field UBUNTU_CODENAME)"
    if [[ -z "${codename}" ]]; then
        version="$(os_detect_os_release_field VERSION)"
        codename="$(os_detect_parenthetical "${version}")"
    fi
    if [[ -z "${codename}" ]]; then
        codename="$(os_detect_lsb_field "Codename")"
    fi
    if [[ -z "${codename}" ]]; then
        redhat="$(os_detect_etc_line redhat-release)"
        if [[ -n "${redhat}" ]]; then
            codename="$(os_detect_parenthetical "${redhat}")"
        fi
    fi
    codename="$(os_detect_or_unknown "${codename}")"
    os_detect_set OSD_CODENAME "${codename}"
    return 0
}

detect_basedon()
{
    local basedon=""
    detect_os
    if [[ -n "${OSD_BASEDON-}" ]]; then
        return 0
    fi
    if [[ "${OSD_OS}" == "Mac OS" ]]; then
        os_detect_set OSD_BASEDON "unknown"
        return 0
    fi
    basedon="$(os_detect_os_release_field ID_LIKE)"
    if [[ -z "${basedon}" && -f "$(os_detect_etc debian_version)" ]]; then
        basedon="debian"
    elif [[ -z "${basedon}" && -f "$(os_detect_etc redhat-release)" ]]; then
        basedon="redhat"
    fi
    basedon="$(os_detect_or_unknown "${basedon}")"
    os_detect_set OSD_BASEDON "${basedon}"
    return 0
}

full_os_detect()
{
    detect_os
    detect_kernel
    detect_architecture
    detect_distribution
    detect_name
    detect_version
    detect_platform_version
    detect_release
    detect_codename
    detect_basedon
    return 0
}

declare -r OS_DETECT_VERSION
export OS_DETECT_VERSION
OS_DETECT_LOADED=1
declare -r OS_DETECT_LOADED
export OS_DETECT_LOADED
