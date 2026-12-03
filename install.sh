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
windows Harness.hub_0.1.2_x64-setup.exe 0526de1d7a38fd4c24dc3dd252b7e563bd0609bd9d2609f5bd08e07f2ee382dd https://github.com/jlsharer/jlsharer.github.io/releases/download/v0.1.2/Harness.hub_0.1.2_x64-setup.exe
windows Harness.hub_0.1.2_x64_en-US.msi 41b839295d17f638cc3ffcd12f01c390c6719c9f5ddfd339d582528c301a1c6c https://github.com/jlsharer/jlsharer.github.io/releases/download/v0.1.2/Harness.hub_0.1.2_x64_en-US.msi
mac Harness.hub_0.1.2_aarch64.dmg 0b7d4ecad1d79b6d7889976b13eae28661f29dea9608960c437015981be543e3 https://github.com/jlsharer/jlsharer.github.io/releases/download/v0.1.2/Harness.hub_0.1.2_aarch64.dmg
linux Harness.hub_0.1.2_amd64.AppImage 2353c7df1504b1a9280779cfa88dcce48f7f168ad2d9d04d22759ef8f0a072ce https://github.com/jlsharer/jlsharer.github.io/releases/download/v0.1.2/Harness.hub_0.1.2_amd64.AppImage
linux Harness.hub_0.1.2_amd64.deb 091109626e6caed5485a02436c6667bb74058d6a0dcc406f3c9df681d106c4a1 https://github.com/jlsharer/jlsharer.github.io/releases/download/v0.1.2/Harness.hub_0.1.2_amd64.deb
linux Harness.hub-0.1.2-1.x86_64.rpm 62e0550aeb4806571650b3e2cfbac6683dfceae3ba321bcd75aa710fd2b089bf https://github.com/jlsharer/jlsharer.github.io/releases/download/v0.1.2/Harness.hub-0.1.2-1.x86_64.rpm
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
