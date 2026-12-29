<p align="center">
  <a href="https://github.com/lupaxa-developers-toolbox">
    <img src="https://raw.githubusercontent.com/the-lupaxa-project/brand-assets/master/logos/organisations/developers-toolbox/readme-logo.png" alt="Developers Toolbox" />
  </a>
</p>

<h1 align="center">Os Detect</h1>

A sourceable Bash include that detects the host operating system. Other
scripts `source` it, call a detector, and read `OSD_*` variables. It reports
the operating system, distribution, version, kernel, and architecture.

## Use

```bash
# shellcheck disable=SC1091
source ./src/os-detect.sh
detect_os
printf '%s\n' "OS: ${OSD_OS}"
```

A second `source` in the same shell is a no-op. The include never prints on
its own. Detection runs only when a detector is called. The file is meant
to be sourced, not executed.

Each `detect_*` fills its own `OSD_*` value. If that detector needs
`OSD_OS`, it runs `detect_os` first. `detect_name` works without a prior
`detect_os` call. A second call to the same detector leaves the existing
readonly value unchanged and returns 0.

A value that cannot be determined is `unknown`. After a detector sets a
variable, that variable is `readonly` and exported.

> **Note:** `OS_DETECT_ROOT` is a test seam. When it is set, Linux file
> lookups use `${OS_DETECT_ROOT}/etc/...`. Callers do not need to set it.

## Functions

| Name                      | Purpose                                              |
| :------------------------ | :--------------------------------------------------- |
| `detect_os`               | Set `OSD_OS` from `uname`. Darwin becomes `Mac OS`.  |
| `detect_kernel`           | Set `OSD_KERNEL` from `uname -r`.                    |
| `detect_architecture`     | Set `OSD_ARCH` from `uname -m`.                      |
| `detect_distribution`     | Set `OSD_DISTRIBUTION`.                              |
| `detect_name`             | Set `OSD_NAME`.                                      |
| `detect_version`          | Set `OSD_VERSION`.                                   |
| `detect_platform_version` | Set `OSD_PLATFORM_VERSION`.                          |
| `detect_release`          | Set `OSD_RELEASE`.                                   |
| `detect_codename`         | Set `OSD_CODENAME`.                                  |
| `detect_basedon`          | Set `OSD_BASEDON`.                                   |
| `full_os_detect`          | Run every detector.                                  |
| `get_version`             | Print `OS_DETECT_VERSION`.                           |

## Variables

| Name                   | Purpose                                         |
| :--------------------- | :---------------------------------------------- |
| `OSD_OS`               | Operating system. Darwin is stored as `Mac OS`. |
| `OSD_DISTRIBUTION`     | Distribution identifier.                        |
| `OSD_NAME`             | Distribution or product name.                   |
| `OSD_CODENAME`         | Release codename.                               |
| `OSD_RELEASE`          | Release string.                                 |
| `OSD_VERSION`          | Version identifier.                             |
| `OSD_PLATFORM_VERSION` | Platform identifier, such as `el-8`.            |
| `OSD_BASEDON`          | Parent distributions from `ID_LIKE`.            |
| `OSD_KERNEL`           | Kernel release.                                 |
| `OSD_ARCH`             | Machine architecture.                           |

`OS_DETECT_VERSION` is the include version. `OS_DETECT_LOADED` is `1` after
the first successful source.

On macOS, `OSD_DISTRIBUTION` is `macos`. Name, version, and release come
from `sw_vers`. Codename, platform version, and based-on are `unknown`.

## Demos

```bash
./demos/os-detect-single-example.sh
./demos/os-detect-full-example.sh
```

The single demo calls `detect_os` and prints `OSD_OS`. The full demo calls
`full_os_detect` and prints every `OSD_*` value in an aligned table. Both
demos work when some fields are `unknown`.

## Development

```bash
make init   # first-time makefile-skills checkout
make check  # bash -n, ShellCheck, and tests/run_all.sh
```

<a href="https://github.com/the-lupaxa-project">
  <img src="https://raw.githubusercontent.com/the-lupaxa-project/brand-assets/master/logos/components/footer-for-child-orgs.svg" alt="The Lupaxa Project Footer" width="100%" />
</a>
