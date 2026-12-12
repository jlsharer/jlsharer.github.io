#!/bin/sh
# Installs Harness hub on macOS or Linux from its latest release (public
# download site D16, R10). It downloads the same installer as the site's
# button, checks its SHA-256 against the value published with this release,
# and stops before running anything when they differ.
#
#   curl -fsSL https://SITE/install.sh | sh
#   curl -fsSL https://SITE/install.sh | sh -s -- --service   (inside WSL)
#
# --service installs the hub for a WSL distribution: the Linux package and
# the `context-optimized` command, which the Windows app starts the hub
# with. Read this script before you run it; it changes nothing else.

set -eu

# The release's files, filled by site/build.mjs: system, name, SHA-256, URL.
# BEGIN FILES
FILES='
windows Harness.hub_0.1.6_x64-setup.exe 1ca7a3bbb1d6980d3442e8700c9a985c026db812ac0b227590d501364cb3bbf8 https://github.com/jlsharer/jlsharer.github.io/releases/download/v0.1.6/Harness.hub_0.1.6_x64-setup.exe
windows Harness.hub_0.1.6_x64_en-US.msi 95cc4975e6ee79a7af08bc6244b9269a97e43f922e3723c40824f48472f892b1 https://github.com/jlsharer/jlsharer.github.io/releases/download/v0.1.6/Harness.hub_0.1.6_x64_en-US.msi
mac Harness.hub_0.1.6_aarch64.dmg 815def796e990e455a9c1d35b0abcd4b890fd40d093ccf71550cc9e0d8decc2d https://github.com/jlsharer/jlsharer.github.io/releases/download/v0.1.6/Harness.hub_0.1.6_aarch64.dmg
linux Harness.hub_0.1.6_amd64.AppImage ab4789101394bbe233053cd0c1db319dfc994b16a5134586d42c4a5ad1afa832 https://github.com/jlsharer/jlsharer.github.io/releases/download/v0.1.6/Harness.hub_0.1.6_amd64.AppImage
linux Harness.hub_0.1.6_amd64.deb a7cea289e267fe9c2501563e41ca69ef312ca08abce5ed1811553559acb0b955 https://github.com/jlsharer/jlsharer.github.io/releases/download/v0.1.6/Harness.hub_0.1.6_amd64.deb
linux Harness.hub-0.1.6-1.x86_64.rpm 76a857440e740811a1615bb87b643e6dc88831542dfa19c4d05feb484517d687 https://github.com/jlsharer/jlsharer.github.io/releases/download/v0.1.6/Harness.hub-0.1.6-1.x86_64.rpm
'
# END FILES

SERVICE=no
for argument in "$@"; do
  case "$argument" in
    --service) SERVICE=yes ;;
    -h | --help)
      sed -n '2,12p' "$0" 2>/dev/null || true
      exit 0
      ;;
    *)
      echo "Unknown option: $argument" >&2
      exit 2
      ;;
  esac
done

say() {
  printf '%s\n' "$*"
}

fail() {
  printf 'Harness hub was not installed: %s\n' "$*" >&2
  exit 1
}

system() {
  if [ -n "${HARNESS_HUB_SYSTEM:-}" ]; then
    printf '%s' "$HARNESS_HUB_SYSTEM"
    return
  fi
  case "$(uname -s)" in
    Darwin) printf 'mac' ;;
    Linux) printf 'linux' ;;
    *) fail "this script is for macOS and Linux; on Windows use install.ps1." ;;
  esac
}

# Prints "name sha url" for the first file of SYSTEM whose name matches PATTERN.
pick() {
  printf '%s\n' "$FILES" | awk -v want="$1" -v pattern="$2" '
    $1 == want && $2 ~ pattern { print $2, $3, $4; exit }
  '
}

sha256() {
  if command -v sha256sum >/dev/null 2>&1; then
    sha256sum "$1" | awk '{ print $1 }'
  elif command -v shasum >/dev/null 2>&1; then
    shasum -a 256 "$1" | awk '{ print $1 }'
  else
    fail "neither sha256sum nor shasum is installed, so the download cannot be checked."
  fi
}

# Downloads URL to FILE and refuses it unless its SHA-256 is WANT.
fetch_checked() {
  url=$1
  want=$2
  file=$3
  say "Downloading $(basename "$file")..."
  curl -fL --proto '=https,file' --progress-bar -o "$file" "$url" ||
    fail "the download from $url failed."
  got=$(sha256 "$file")
  if [ "$got" != "$want" ]; then
    rm -f "$file"
    fail "the SHA-256 does not match this release (expected $want, got $got). Nothing was run."
  fi
  say "SHA-256 checked: $got"
}

install_mac() {
  set -- $(pick mac '\\.dmg$')
  [ $# -eq 3 ] || fail "this release has no macOS disk image."
  fetch_checked "$3" "$2" "$WORK/$1"
  if [ "$(uname -m)" != "arm64" ] && [ -z "${HARNESS_HUB_SYSTEM:-}" ]; then
    fail "this release is for Apple Silicon Macs only."
  fi
  mount=$(hdiutil attach -nobrowse -readonly "$WORK/$1" | awk -F '\t' 'END { print $NF }')
  app=$(find "$mount" -maxdepth 1 -name '*.app' | head -n 1)
  [ -n "$app" ] || fail "the disk image holds no app."
  target="/Applications/$(basename "$app")"
  rm -rf "$target"
  cp -R "$app" /Applications/
  hdiutil detach "$mount" -quiet || true
  # The download was checked above, so the first open needs no Gatekeeper prompt.
  xattr -dr com.apple.quarantine "$target" 2>/dev/null || true
  say "Installed $target."
  open "$target"
}

install_linux_deb() {
  set -- $(pick linux '\\.deb$')
  [ $# -eq 3 ] || return 1
  fetch_checked "$3" "$2" "$WORK/$1"
  say "Installing the package (this asks for your password)..."
  sudo apt-get install -y "$WORK/$1" || fail "the package did not install."
  say "Installed Harness hub."
  return 0
}

install_linux_appimage() {
  set -- $(pick linux '\\.AppImage$')
  [ $# -eq 3 ] || fail "this release has no Linux AppImage."
  fetch_checked "$3" "$2" "$WORK/$1"
  mkdir -p "$HOME/.local/bin"
  target="$HOME/.local/bin/harness-hub.AppImage"
  mv "$WORK/$1" "$target"
  chmod +x "$target"
  say "Installed $target."
}

# The command the Windows app runs inside WSL: the hub the package carries,
# on the Node the package carries.
link_service() {
  hub=$(find /usr/lib /opt -path '*/hub/node_modules/context-optimized/bin/context-optimized.mjs' 2>/dev/null | head -n 1)
  [ -n "$hub" ] || fail "the package's hub was not found under /usr/lib or /opt."
  node=$(command -v node || true)
  [ -n "$node" ] || fail "the package's Node was not found."
  mkdir -p "$HOME/.local/bin"
  cat >"$HOME/.local/bin/context-optimized" <<EOF
#!/bin/sh
exec "$node" "$hub" "\$@"
EOF
  chmod +x "$HOME/.local/bin/context-optimized"
  say "Linked ~/.local/bin/context-optimized. Open Harness hub on Windows; its Welcome finds this distribution."
}

[ -n "$FILES" ] || fail "this copy of the script has no release files; download it from the site."
WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT INT TERM

case "$(system)" in
  mac)
    [ "$SERVICE" = no ] || fail "--service is for a WSL distribution."
    install_mac
    ;;
  linux)
    format=${HARNESS_HUB_LINUX_FORMAT:-}
    if [ "$SERVICE" = yes ]; then
      install_linux_deb || fail "this release has no .deb package for the hub service."
      link_service
    elif [ "$format" = appimage ] || ! command -v apt-get >/dev/null 2>&1; then
      install_linux_appimage
    else
      install_linux_deb || install_linux_appimage
    fi
    ;;
  *) fail "this script is for macOS and Linux." ;;
esac
