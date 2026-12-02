#!/bin/sh
# Installs the Workshop for this Mac user. Paste one line in Terminal, once:
#
#   curl -fsSL https://raw.githubusercontent.com/rizz0/workshop-install/main/install.sh | sh
#
# THIS FILE IS PUBLIC. Every push to main copies it to the public repo rizz0/workshop-install
# (.github/workflows/publish-installer.yml), so people can run it before they're signed in to
# GitHub. Never put a key, a password or anything private in it.
#
# No admin password: everything goes into your own home folder, and a Workshop app into your
# Applications. It signs you in to GitHub once (the Workshop's code is a private repo there, and
# the Workshop reuses the sign-in), clones the Workshop and builds it. Running it again updates
# the Workshop and keeps your data.
#
# Everything runs inside main(), called on the last line: when the script comes in through a
# pipe, nothing can read the rest of it as input, and a cut-off download doesn't run half.

main() {
  set -eu
  REPO="${WORKSHOP_REPO:-rizz0/workshop}"
  # One folder: the code in app, Node in node, everything people make in data. Updating only
  # ever replaces app (and node, for a new Node).
  APP_DIR="${WORKSHOP_APP_DIR:-$HOME/workshop}"
  DATA="${WORKSHOP_HOME:-$APP_DIR/data}"
  APPS="${WORKSHOP_APPLICATIONS:-$HOME/Applications}"
  PORT="${WORKSHOP_PORT:-8000}"
  NODE_VERSION=22.23.5
  GH_VERSION=2.106.0 # the same as server/tools.ts, so the Workshop reuses it
  case "$(uname -m)" in arm64) ARCH=arm64 GOARCH=arm64 ;; *) ARCH=x64 GOARCH=amd64 ;; esac
  TMP=$(mktemp -d)
  trap 'rm -rf "$TMP"' EXIT
  # git and gh with the Workshop's own settings and sign-in, never this Mac's or the user's.
  export GIT_CONFIG_NOSYSTEM=1 GIT_TERMINAL_PROMPT=0 GH_NO_UPDATE_NOTIFIER=1
  PATH="$APP_DIR/node/bin:/usr/bin:/bin:/usr/sbin:/sbin"
  export PATH

  echo ""
  echo "Installing the Workshop. This takes a few minutes."

  # A folder of that name that isn't the Workshop's is someone else's: leave it alone.
  if [ -d "$APP_DIR" ] && [ -n "$(ls -A "$APP_DIR")" ] && [ ! -d "$APP_DIR/app" ] && [ ! -d "$APP_DIR/node" ] && [ ! -d "$APP_DIR/data" ]; then
    fail "There is already a folder $APP_DIR, and it isn't the Workshop. Rename or move it, then paste the line again."
  fi

  # git comes with Apple's developer tools. Asking for them opens Apple's own install window.
  if ! xcode-select -p >/dev/null 2>&1; then
    echo ""
    echo "First, the Workshop needs Apple's developer tools."
    echo "A window opens now: click Install and wait until it says it's done."
    echo "Then paste the same line here again."
    xcode-select --install >/dev/null 2>&1 </dev/null || true
    exit 1
  fi

  step 1 "Getting Node, which the Workshop runs on"
  if [ "$("$APP_DIR/node/bin/node" -v 2>/dev/null || true)" != "v$NODE_VERSION" ]; then
    name="node-v$NODE_VERSION-darwin-$ARCH"
    fetch "https://nodejs.org/dist/v$NODE_VERSION/$name.tar.gz" "$TMP/node.tar.gz"
    fetch "https://nodejs.org/dist/v$NODE_VERSION/SHASUMS256.txt" "$TMP/node-sums"
    verify "$TMP/node.tar.gz" "$TMP/node-sums" "$name.tar.gz"
    tar -xzf "$TMP/node.tar.gz" -C "$TMP" </dev/null
    mkdir -p "$APP_DIR"
    rm -rf "$APP_DIR/node"
    mv "$TMP/$name" "$APP_DIR/node"
  fi

  step 2 "Getting GitHub's sign-in tool"
  GH_DIR="$DATA/tools/gh/$GH_VERSION"
  GH="$GH_DIR/bin/gh"
  if [ ! -x "$GH" ]; then
    name="gh_${GH_VERSION}_macOS_$GOARCH"
    base="https://github.com/cli/cli/releases/download/v$GH_VERSION"
    fetch "$base/$name.zip" "$TMP/gh.zip"
    fetch "$base/gh_${GH_VERSION}_checksums.txt" "$TMP/gh-sums"
    verify "$TMP/gh.zip" "$TMP/gh-sums" "$name.zip"
    ditto -x -k "$TMP/gh.zip" "$TMP" </dev/null
    mkdir -p "$(dirname "$GH_DIR")"
    rm -rf "$GH_DIR"
    mv "$TMP/$name" "$GH_DIR"
  fi

  step 3 "Signing in to GitHub"
  mkdir -p "$DATA/home"
  if HOME="$DATA/home" "$GH" auth status --hostname github.com >/dev/null 2>&1 </dev/null; then
    echo "Already signed in."
  else
    echo "The Workshop's code is on GitHub. Sign in once; the Workshop remembers it."
    echo "Copy the code below, press Return, and type it on the GitHub page that opens."
    echo ""
    HOME="$DATA/home" "$GH" auth login --hostname github.com --git-protocol https --web --insecure-storage --skip-ssh-key </dev/tty ||
      fail "The GitHub sign-in didn't finish. Paste the line again to retry."
  fi

  step 4 "Building your Workshop"
  # A GitHub repo (owner/name), or a git URL or folder (for testing).
  case "$REPO" in
    /* | *://*) clone() { git clone --quiet "$REPO" "$TMP/app"; } ;;
    *) clone() { HOME="$DATA/home" "$GH" repo clone "$REPO" "$TMP/app" -- --quiet; } ;;
  esac
  if ! clone </dev/null >"$TMP/clone.log" 2>&1; then
    tail -5 "$TMP/clone.log"
    fail "Couldn't get the Workshop from GitHub. If it says \"not found\", your GitHub account can't see $REPO yet: ask Bas for access, then paste the line again."
  fi
  if ! (cd "$TMP/app" && npm ci --no-audit --no-fund --loglevel=error && npm run --silent build) </dev/null >"$TMP/build.log" 2>&1; then
    tail -20 "$TMP/build.log"
    fail "Installing didn't work. The lines above say why."
  fi
  # A Workshop that's already running is the old version: quit it before swapping in the new one.
  if curl -fsS -X POST "http://127.0.0.1:$PORT/api/quit" >/dev/null 2>&1 </dev/null; then sleep 3; fi
  rm -rf "$APP_DIR/app"
  mv "$TMP/app" "$APP_DIR/app"

  step 5 "Adding Workshop to your Applications"
  make_app

  # An update from inside the Workshop: start the new one quietly, the page reloads by itself.
  if [ -n "${WORKSHOP_RELAUNCH:-}" ]; then
    open "$APPS/Workshop.app" --args --background </dev/null
    return
  fi
  echo ""
  echo "Done. The Workshop opens in your browser now, and you can close this window."
  echo "Next time: press Command and Space, type Workshop, press Return."
  open "$APPS/Workshop.app" </dev/null
}

step() { printf '\n%s/5  %s…\n' "$1" "$2"; }
fail() { printf '\n%s\n' "$1" >&2; exit 1; }
fetch() { curl -fsSL "$1" -o "$2" </dev/null || fail "Couldn't download $1. Check your internet connection and paste the line again."; }
# A download must match the checksum its publisher lists for it.
verify() {
  want=$(awk -v f="$3" '$2 == f { print $1 }' "$2")
  got=$(shasum -a 256 "$1" | awk '{ print $1 }')
  [ -n "$want" ] && [ "$want" = "$got" ] || fail "The download of $3 didn't match its checksum. Paste the line again to retry."
}

# The Workshop app: opens the Workshop in the browser, starting it first if it isn't running.
# It's a small script, made on this Mac, so macOS opens it without asking.
make_app() {
  app="$APPS/Workshop.app"
  mkdir -p "$APPS"
  rm -rf "$app"
  mkdir -p "$app/Contents/MacOS"
  cat >"$app/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleExecutable</key><string>Workshop</string>
  <key>CFBundleIdentifier</key><string>com.poki.workshop</string>
  <key>CFBundleName</key><string>Workshop</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>0.1</string>
</dict>
</plist>
PLIST
  cat >"$app/Contents/MacOS/Workshop" <<LAUNCHER
#!/bin/sh
# Opens the Workshop: starts it if it isn't running, then opens it in the browser.
URL="http://127.0.0.1:$PORT"
if ! curl -fsS -o /dev/null "\$URL/api/state"; then
  mkdir -p "$DATA/logs"
  cd "$APP_DIR/app" || exit 1
  WORKSHOP_HOME="$DATA" WORKSHOP_PORT="$PORT" WORKSHOP_APPLICATIONS="$APPS" NODE_ENV=production PATH="$APP_DIR/node/bin:/usr/bin:/bin:/usr/sbin:/sbin" \\
    nohup "$APP_DIR/node/bin/node" --import tsx server/index.ts >>"$DATA/logs/workshop.log" 2>&1 </dev/null &
  i=0
  while [ \$i -lt 60 ] && ! curl -fsS -o /dev/null "\$URL/api/state"; do sleep 0.5; i=\$((i + 1)); done
fi
${WORKSHOP_NO_OPEN:+exit 0}
[ "\${1:-}" = "--background" ] && exit 0
open "\$URL"
LAUNCHER
  chmod +x "$app/Contents/MacOS/Workshop"
}

main "$@"
