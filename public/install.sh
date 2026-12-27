#!/bin/sh
# Install the app2it CLI on macOS or Linux:
#
#   curl -fsSL https://app2it.com/install.sh | sh
#
# It downloads the CLI from https://github.com/app2it/app2it/releases, refuses it
# unless it matches the release's checksums, and copies it to /usr/local/bin, or to
# ~/.local/bin when that isn't writable. It never uses sudo. If cosign is installed,
# it also checks that app2it's own release workflow built the release.
#
#   APP2IT_VERSION=v0.1.0         install this version instead of the latest
#   APP2IT_INSTALL_DIR=~/bin      install here instead
#
# The whole script is one function called on the last line, so a download that is
# cut short runs nothing.
set -eu

fail() {
  echo "app2it install: $*" >&2
  exit 1
}

main() {
  releases=${APP2IT_RELEASES_URL:-https://github.com/app2it/app2it/releases}
  command -v curl >/dev/null || fail "curl is required"

  case "$(uname -s)" in
    Darwin) os=darwin ;;
    Linux) os=linux ;;
    *) fail "there is no build for $(uname -s). On Windows, use WSL." ;;
  esac
  case "$(uname -m)" in
    arm64 | aarch64) arch=arm64 ;;
    x86_64 | amd64) arch=amd64 ;;
    *) fail "there is no build for $(uname -m)" ;;
  esac
  file=app2it-$os-$arch

  version=${APP2IT_VERSION:-}
  if [ -z "$version" ]; then
    # GitHub redirects /latest to /tag/<version>.
    latest=$(curl -fsSL -o /dev/null -w '%{url_effective}' "$releases/latest") || fail "could not find the latest release"
    version=${latest##*/}
  fi
  echo "$version" | grep -Eq '^v[0-9]+\.[0-9]+\.[0-9]+(-[0-9A-Za-z.-]+)?$' || fail "not a version: $version"

  tmp=$(mktemp -d)
  staged=
  trap 'rm -rf "$tmp"; [ -z "$staged" ] || rm -f "$staged"' EXIT
  trap 'exit 1' HUP INT TERM

  echo "Downloading app2it $version for $os/$arch"
  for name in "$file" SHA256SUMS; do
    curl -fsSL -o "$tmp/$name" "$releases/download/$version/$name" || fail "could not download $name for $version"
  done

  want=$(awk -v f="$file" '$2 == f { print $1 }' "$tmp/SHA256SUMS")
  if command -v sha256sum >/dev/null; then
    have=$(sha256sum "$tmp/$file" | cut -d' ' -f1)
  elif command -v shasum >/dev/null; then
    have=$(shasum -a 256 "$tmp/$file" | cut -d' ' -f1)
  else
    fail "sha256sum or shasum is required"
  fi
  [ -n "$want" ] && [ "$want" = "$have" ] || fail "the download doesn't match its checksum, so nothing was installed"
  echo "Checksum OK"

  if command -v cosign >/dev/null; then
    curl -fsSL -o "$tmp/bundle" "$releases/download/$version/SHA256SUMS.sigstore.json" || fail "could not download the signature"
    cosign verify-blob --new-bundle-format --bundle "$tmp/bundle" \
      --certificate-identity "https://github.com/app2it/app2it/.github/workflows/release.yml@refs/tags/$version" \
      --certificate-oidc-issuer https://token.actions.githubusercontent.com \
      "$tmp/SHA256SUMS" >"$tmp/cosign.log" 2>&1 || {
      cat "$tmp/cosign.log" >&2
      fail "the signature check failed, so nothing was installed (cosign 2.6 or later is needed)"
    }
    echo "Signature OK"
  else
    echo "Signature not checked, because cosign isn't installed"
  fi

  dir=${APP2IT_INSTALL_DIR:-}
  if [ -z "$dir" ]; then
    if [ -d /usr/local/bin ] && [ -w /usr/local/bin ]; then
      dir=/usr/local/bin
    else
      dir=${HOME:?HOME is not set}/.local/bin
    fi
  fi
  mkdir -p "$dir"
  # Copy next to the target and rename, so a running CLI is replaced safely.
  staged=$dir/.app2it.$$
  cp "$tmp/$file" "$staged"
  chmod 755 "$staged"
  mv -f "$staged" "$dir/app2it"
  staged=

  echo "Installed $("$dir/app2it" version) to $dir/app2it"
  case ":$PATH:" in
    *":$dir:"*) ;;
    *) echo "Add $dir to your PATH to run it as app2it." ;;
  esac
  echo "Next: app2it login <your platform domain>"
}

main "$@"
