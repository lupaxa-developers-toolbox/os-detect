#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
INCLUDE="${ROOT}/src/os-detect.sh"
FAILS=0
PREREQ_DIR=""
LINUX_ROOT=""

assert_eq()
{
    local got="$1"
    local want="$2"
    local name="$3"
    if [[ "${got}" == "${want}" ]]; then
        printf 'PASS  %s\n' "${name}"
        return 0
    fi
    printf 'FAIL  %s\n' "${name}"
    printf '      got:  [%s]\n' "${got}"
    printf '      want: [%s]\n' "${want}"
    FAILS=$((FAILS + 1))
}

assert_contains()
{
    local haystack="$1"
    local needle="$2"
    local name="$3"
    if [[ "${haystack}" == *"${needle}"* ]]; then
        printf 'PASS  %s\n' "${name}"
        return 0
    fi
    printf 'FAIL  %s\n' "${name}"
    printf '      missing: [%s]\n' "${needle}"
    printf '      output:  [%s]\n' "${haystack}"
    FAILS=$((FAILS + 1))
}

assert_not_contains()
{
    local haystack="$1"
    local needle="$2"
    local name="$3"
    if [[ "${haystack}" != *"${needle}"* ]]; then
        printf 'PASS  %s\n' "${name}"
        return 0
    fi
    printf 'FAIL  %s\n' "${name}"
    printf '      unexpectedly found: [%s]\n' "${needle}"
    FAILS=$((FAILS + 1))
}

assert_known()
{
    local got="$1"
    local name="$2"
    if [[ -n "${got}" && "${got}" != "unknown" ]]; then
        printf 'PASS  %s\n' "${name}"
        return 0
    fi
    printf 'FAIL  %s\n' "${name}"
    printf '      got:  [%s]\n' "${got}"
    printf '      want: [non-empty and not unknown]\n'
    FAILS=$((FAILS + 1))
}

dump_value()
{
    local dump="$1"
    local key="$2"
    local line
    while IFS= read -r line; do
        if [[ "${line}" == "${key}="* ]]; then
            printf '%s\n' "${line#*=}"
            return 0
        fi
    done <<< "${dump}"
    printf '%s\n' ""
}

cleanup_prereq()
{
    if [[ -n "${PREREQ_DIR}" && -d "${PREREQ_DIR}" ]]; then
        rm -rf "${PREREQ_DIR}"
    fi
}

cleanup_linux_root()
{
    if [[ -n "${LINUX_ROOT}" && -d "${LINUX_ROOT}" ]]; then
        rm -rf "${LINUX_ROOT}"
        LINUX_ROOT=""
    fi
}

cleanup_temps()
{
    cleanup_prereq
    cleanup_linux_root
}

trap cleanup_temps EXIT

make_linux_root()
{
    LINUX_ROOT="$(mktemp -d)"
    mkdir -p "${LINUX_ROOT}/etc" "${LINUX_ROOT}/bin"
    cat > "${LINUX_ROOT}/bin/uname" <<'EOF'
#!/usr/bin/env bash
case "${1-}" in
    -r) printf '6.1.0\n' ;;
    -m) printf 'x86_64\n' ;;
    *) printf 'Linux\n' ;;
esac
EOF
    chmod +x "${LINUX_ROOT}/bin/uname"
    cat > "${LINUX_ROOT}/bin/lsb_release" <<'EOF'
#!/usr/bin/env bash
exit 1
EOF
    chmod +x "${LINUX_ROOT}/bin/lsb_release"
}

write_os_release()
{
    cat > "${LINUX_ROOT}/etc/os-release" <<'EOF'
NAME="AlmaLinux"
ID="almalinux"
ID_LIKE="rhel centos fedora"
VERSION_ID="8.5"
VERSION="8.5 (Arctic Sphynx)"
PLATFORM_ID="platform:el8"
EOF
}

# ---------------------------------------------------------------------------
# First source sets the guard
# ---------------------------------------------------------------------------
first_rc=0
first_out="$(
    # shellcheck disable=SC2016
    bash -c '
        set -euo pipefail
        # shellcheck disable=SC1090,SC1091
        source "$1"
        printf "%s\n" "${OS_DETECT_LOADED-}"
    ' bash "${INCLUDE}"
)" || first_rc=$?
assert_eq "${first_rc}" "0" "first source exits 0"
assert_eq "${first_out}" "1" "first source sets the guard"

# ---------------------------------------------------------------------------
# Second source is a no-op
# ---------------------------------------------------------------------------
second_rc=0
second_err="$(
    # shellcheck disable=SC2016
    bash -c '
        set -euo pipefail
        # shellcheck disable=SC1090,SC1091
        source "$1"
        source "$1"
        printf "ok\n"
    ' bash "${INCLUDE}" 2>&1
)" || second_rc=$?
assert_eq "${second_rc}" "0" "second source exits 0"
assert_contains "${second_err}" "ok" "second source continues"
assert_not_contains "${second_err}" "readonly variable" "second source prints no readonly errors"

# ---------------------------------------------------------------------------
# Executing the include exits 1
# ---------------------------------------------------------------------------
exec_rc=0
exec_err="$("${INCLUDE}" 2>&1)" || exec_rc=$?
assert_eq "${exec_rc}" "1" "executing the include exits 1"
assert_contains "${exec_err}" "must be sourced" "executing the include says it must be sourced"

# ---------------------------------------------------------------------------
# Sourcing does not enable extglob
# ---------------------------------------------------------------------------
extglob_rc=0
extglob_out="$(
    # shellcheck disable=SC2016
    bash -c '
        set -euo pipefail
        shopt -u extglob
        # shellcheck disable=SC1090,SC1091
        source "$1"
        shopt -p extglob || true
    ' bash "${INCLUDE}"
)" || extglob_rc=$?
assert_eq "${extglob_rc}" "0" "extglob check exits 0"
assert_eq "${extglob_out}" "shopt -u extglob" "sourcing leaves extglob off"

# ---------------------------------------------------------------------------
# Missing awk does not exit the caller
# ---------------------------------------------------------------------------
PREREQ_DIR="$(mktemp -d)"
ln -s "$(command -v bash)" "${PREREQ_DIR}/bash"
ln -s "$(command -v uname)" "${PREREQ_DIR}/uname"
prereq_rc=0
prereq_err="$(
    # shellcheck disable=SC2016
    PATH="${PREREQ_DIR}" bash -c 'source "$1"; printf "alive\n"' bash "${INCLUDE}" 2>&1
)" || prereq_rc=$?
assert_eq "${prereq_rc}" "0" "missing awk lets the caller finish"
assert_contains "${prereq_err}" "alive" "missing awk leaves the caller alive"
assert_contains "${prereq_err}" "awk" "missing awk is reported"
cleanup_prereq
PREREQ_DIR=""

# ---------------------------------------------------------------------------
# macOS assertions (Darwin only)
# ---------------------------------------------------------------------------
if [[ "$(uname -s)" == "Darwin" ]]; then
    # -----------------------------------------------------------------------
    # full_os_detect on this Mac
    # -----------------------------------------------------------------------
    mac_dump="$(
        # shellcheck disable=SC2016
        bash -c '
            source "$1"
            full_os_detect
            printf "os=%s\n" "${OSD_OS}"
            printf "dist=%s\n" "${OSD_DISTRIBUTION}"
            printf "name=%s\n" "${OSD_NAME}"
            printf "version=%s\n" "${OSD_VERSION}"
            printf "release=%s\n" "${OSD_RELEASE}"
            printf "kernel=%s\n" "${OSD_KERNEL}"
            printf "arch=%s\n" "${OSD_ARCH}"
            printf "codename=%s\n" "${OSD_CODENAME}"
            printf "platform=%s\n" "${OSD_PLATFORM_VERSION}"
            printf "basedon=%s\n" "${OSD_BASEDON}"
        ' bash "${INCLUDE}"
    )" || true
    mac_os="$(dump_value "${mac_dump}" "os")"
    mac_dist="$(dump_value "${mac_dump}" "dist")"
    mac_name="$(dump_value "${mac_dump}" "name")"
    mac_version="$(dump_value "${mac_dump}" "version")"
    mac_release="$(dump_value "${mac_dump}" "release")"
    mac_kernel="$(dump_value "${mac_dump}" "kernel")"
    mac_arch="$(dump_value "${mac_dump}" "arch")"
    mac_codename="$(dump_value "${mac_dump}" "codename")"
    mac_platform="$(dump_value "${mac_dump}" "platform")"
    mac_basedon="$(dump_value "${mac_dump}" "basedon")"
    assert_eq "${mac_os}" "Mac OS" "full_os_detect sets OSD_OS to Mac OS"
    assert_eq "${mac_dist}" "macos" "full_os_detect sets OSD_DISTRIBUTION to macos"
    assert_known "${mac_name}" "full_os_detect sets a known OSD_NAME"
    assert_known "${mac_version}" "full_os_detect sets a known OSD_VERSION"
    assert_known "${mac_release}" "full_os_detect sets a known OSD_RELEASE"
    assert_known "${mac_kernel}" "full_os_detect sets a known OSD_KERNEL"
    assert_known "${mac_arch}" "full_os_detect sets a known OSD_ARCH"
    assert_eq "${mac_codename}" "unknown" "full_os_detect sets OSD_CODENAME to unknown"
    assert_eq "${mac_platform}" "unknown" "full_os_detect sets OSD_PLATFORM_VERSION to unknown"
    assert_eq "${mac_basedon}" "unknown" "full_os_detect sets OSD_BASEDON to unknown"

    # -----------------------------------------------------------------------
    # detect_name alone on this Mac
    # -----------------------------------------------------------------------
    name_dump="$(
        # shellcheck disable=SC2016
        bash -c 'source "$1"; detect_name; printf "os=%s\nname=%s\n" "${OSD_OS}" "${OSD_NAME}"' bash "${INCLUDE}"
    )" || true
    name_os="$(dump_value "${name_dump}" "os")"
    name_name="$(dump_value "${name_dump}" "name")"
    assert_eq "${name_os}" "Mac OS" "detect_name alone sets OSD_OS to Mac OS"
    assert_known "${name_name}" "detect_name alone sets a known OSD_NAME"

    # -----------------------------------------------------------------------
    # detect_release alone on this Mac
    # -----------------------------------------------------------------------
    release_dump="$(
        # shellcheck disable=SC2016
        bash -c 'source "$1"; detect_release; printf "os=%s\nrelease=%s\n" "${OSD_OS}" "${OSD_RELEASE}"' bash "${INCLUDE}"
    )" || true
    release_os="$(dump_value "${release_dump}" "os")"
    release_release="$(dump_value "${release_dump}" "release")"
    assert_eq "${release_os}" "Mac OS" "detect_release alone sets OSD_OS to Mac OS"
    assert_known "${release_release}" "detect_release alone sets a known OSD_RELEASE"
else
    printf 'SKIP  macOS assertions (host uname -s is %s)\n' "$(uname -s)"
fi

# ---------------------------------------------------------------------------
# Linux detection from a stub os-release
# ---------------------------------------------------------------------------
make_linux_root
write_os_release

linux_platform="$(
    # shellcheck disable=SC2016
    PATH="${LINUX_ROOT}/bin:${PATH}" OS_DETECT_ROOT="${LINUX_ROOT}" \
        bash -c 'source "$1"; detect_platform_version; printf "%s\n" "${OSD_PLATFORM_VERSION}"' bash "${INCLUDE}"
)" || true
assert_eq "${linux_platform}" "el-8" "detect_platform_version returns el-8 from PLATFORM_ID"

linux_full_dump="$(
    # shellcheck disable=SC2016
    PATH="${LINUX_ROOT}/bin:${PATH}" OS_DETECT_ROOT="${LINUX_ROOT}" \
        bash -c '
            source "$1"
            full_os_detect
            printf "dist=%s\n" "${OSD_DISTRIBUTION}"
            printf "name=%s\n" "${OSD_NAME}"
            printf "version=%s\n" "${OSD_VERSION}"
            printf "release=%s\n" "${OSD_RELEASE}"
            printf "codename=%s\n" "${OSD_CODENAME}"
            printf "basedon=%s\n" "${OSD_BASEDON}"
            printf "kernel=%s\n" "${OSD_KERNEL}"
            printf "arch=%s\n" "${OSD_ARCH}"
        ' bash "${INCLUDE}"
)" || true
assert_eq "$(dump_value "${linux_full_dump}" "dist")" "almalinux" "detect_distribution returns almalinux with quotes stripped"
assert_eq "$(dump_value "${linux_full_dump}" "name")" "AlmaLinux" "detect_name returns NAME from os-release"
assert_eq "$(dump_value "${linux_full_dump}" "version")" "8.5" "detect_version returns VERSION_ID from os-release"
assert_eq "$(dump_value "${linux_full_dump}" "release")" "8.5" "detect_release returns VERSION_ID when present"
assert_eq "$(dump_value "${linux_full_dump}" "codename")" "Arctic Sphynx" "detect_codename returns parenthetical VERSION when UBUNTU_CODENAME is missing"
assert_eq "$(dump_value "${linux_full_dump}" "basedon")" "rhel centos fedora" "detect_basedon returns ID_LIKE from os-release"
assert_eq "$(dump_value "${linux_full_dump}" "kernel")" "6.1.0" "detect_kernel returns stub uname -r"
assert_eq "$(dump_value "${linux_full_dump}" "arch")" "x86_64" "detect_architecture returns stub uname -m"

cat > "${LINUX_ROOT}/etc/os-release" <<'EOF'
NAME='AlmaLinux'
ID='almalinux'
EOF

linux_single_quoted="$(
    # shellcheck disable=SC2016
    PATH="${LINUX_ROOT}/bin:${PATH}" OS_DETECT_ROOT="${LINUX_ROOT}" \
        bash -c 'source "$1"; detect_distribution; printf "%s\n" "${OSD_DISTRIBUTION}"' bash "${INCLUDE}"
)" || true
assert_eq "${linux_single_quoted}" "almalinux" "detect_distribution strips single quotes from ID"

linux_single_quoted_name="$(
    # shellcheck disable=SC2016
    PATH="${LINUX_ROOT}/bin:${PATH}" OS_DETECT_ROOT="${LINUX_ROOT}" \
        bash -c 'source "$1"; detect_name; printf "%s\n" "${OSD_NAME}"' bash "${INCLUDE}"
)" || true
assert_eq "${linux_single_quoted_name}" "AlmaLinux" "detect_name strips single quotes from NAME"

cat > "${LINUX_ROOT}/etc/os-release" <<'EOF'
NAME="AlmaLinux"
ID="almalinux"
ID_LIKE="rhel centos fedora"
PLATFORM_ID="platform:el8"
EOF

linux_version="$(
    # shellcheck disable=SC2016
    PATH="${LINUX_ROOT}/bin:${PATH}" OS_DETECT_ROOT="${LINUX_ROOT}" \
        bash -c 'source "$1"; detect_version; printf "%s\n" "${OSD_VERSION}"' bash "${INCLUDE}"
)" || true
assert_eq "${linux_version}" "unknown" "detect_version returns unknown when VERSION_ID and VERSION are missing"

cat > "${LINUX_ROOT}/etc/os-release" <<'EOF'
NAME="AlmaLinux"
ID="almalinux"
VERSION="8.5 (Arctic Sphynx)"
EOF

linux_release_from_version="$(
    # shellcheck disable=SC2016
    PATH="${LINUX_ROOT}/bin:${PATH}" OS_DETECT_ROOT="${LINUX_ROOT}" \
        bash -c 'source "$1"; detect_release; printf "%s\n" "${OSD_RELEASE}"' bash "${INCLUDE}"
)" || true
assert_eq "${linux_release_from_version}" "8.5 (Arctic Sphynx)" "detect_release returns VERSION when VERSION_ID is missing"

cat > "${LINUX_ROOT}/etc/os-release" <<'EOF'
NAME="Ubuntu"
ID="ubuntu"
VERSION_ID="22.04"
VERSION="22.04.3 LTS (Jammy Jellyfish)"
UBUNTU_CODENAME="jammy"
EOF

linux_ubuntu_codename="$(
    # shellcheck disable=SC2016
    PATH="${LINUX_ROOT}/bin:${PATH}" OS_DETECT_ROOT="${LINUX_ROOT}" \
        bash -c 'source "$1"; detect_codename; printf "%s\n" "${OSD_CODENAME}"' bash "${INCLUDE}"
)" || true
assert_eq "${linux_ubuntu_codename}" "jammy" "detect_codename prefers UBUNTU_CODENAME over parenthetical VERSION"

rm -f "${LINUX_ROOT}/etc/os-release"
printf '%s\n' "CentOS Linux release 7.9.2009 (Core)" > "${LINUX_ROOT}/etc/redhat-release"

redhat_dump="$(
    # shellcheck disable=SC2016
    PATH="${LINUX_ROOT}/bin:${PATH}" OS_DETECT_ROOT="${LINUX_ROOT}" \
        bash -c '
            source "$1"
            full_os_detect
            printf "dist=%s\n" "${OSD_DISTRIBUTION}"
            printf "release=%s\n" "${OSD_RELEASE}"
            printf "codename=%s\n" "${OSD_CODENAME}"
            printf "basedon=%s\n" "${OSD_BASEDON}"
        ' bash "${INCLUDE}"
)" || true
assert_eq "$(dump_value "${redhat_dump}" "dist")" "CentOS Linux" "detect_distribution falls back to redhat-release"
assert_eq "$(dump_value "${redhat_dump}" "release")" "7.9.2009" "detect_release falls back to redhat-release"
assert_eq "$(dump_value "${redhat_dump}" "codename")" "Core" "detect_codename falls back to redhat-release"
assert_eq "$(dump_value "${redhat_dump}" "basedon")" "redhat" "detect_basedon is redhat when ID_LIKE is empty and redhat-release exists"

rm -f "${LINUX_ROOT}/etc/redhat-release"
printf '%s\n' "12.5" > "${LINUX_ROOT}/etc/debian_version"

debian_dump="$(
    # shellcheck disable=SC2016
    PATH="${LINUX_ROOT}/bin:${PATH}" OS_DETECT_ROOT="${LINUX_ROOT}" \
        bash -c '
            source "$1"
            full_os_detect
            printf "release=%s\n" "${OSD_RELEASE}"
            printf "basedon=%s\n" "${OSD_BASEDON}"
        ' bash "${INCLUDE}"
)" || true
assert_eq "$(dump_value "${debian_dump}" "release")" "12.5" "detect_release falls back to debian_version"
assert_eq "$(dump_value "${debian_dump}" "basedon")" "debian" "detect_basedon is debian when ID_LIKE is empty and debian_version exists"

cleanup_linux_root

if [[ "${FAILS}" -ne 0 ]]; then
    printf 'FAILED: %s assertion(s)\n' "${FAILS}" >&2
    exit 1
fi

echo "PASS: test_os_detect.sh"
