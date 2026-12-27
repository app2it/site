#!/bin/sh
# Tests public/install.sh against a fake release served from this machine.
set -eu
script=$(cd "$(dirname "$0")/.." && pwd)/public/install.sh
tmp=$(mktemp -d)
trap 'kill "$server" 2>/dev/null || true; rm -rf "$tmp"' EXIT
sum() { if command -v sha256sum >/dev/null; then sha256sum "$@"; else shasum -a 256 "$@"; fi; }

rel=$tmp/www/download/v9.9.9
mkdir -p "$rel" "$tmp/www/tag" "$tmp/tools"
for t in darwin-arm64 darwin-amd64 linux-arm64 linux-amd64; do
  printf '#!/bin/sh\necho "app2it CLI version v9.9.9"\n' >"$rel/app2it-$t"
done
(cd "$rel" && sum app2it-* >SHA256SUMS)
echo '{}' >"$rel/SHA256SUMS.sigstore.json"
cp -R "$rel" "$tmp/www/download/v9.9.8"
for f in "$tmp"/www/download/v9.9.8/app2it-*; do echo tampered >>"$f"; done
echo ok >"$tmp/www/tag/v9.9.9"

cat >"$tmp/server.py" <<'PY'
import functools, http.server, sys
class H(http.server.SimpleHTTPRequestHandler):
    def do_GET(self):
        if self.path == "/latest":
            self.send_response(302); self.send_header("Location", "/tag/v9.9.9"); self.end_headers()
        else:
            super().do_GET()
    def log_message(self, *a): pass
s = http.server.ThreadingHTTPServer(("127.0.0.1", 0), functools.partial(H, directory=sys.argv[1]))
open(sys.argv[2], "w").write(str(s.server_port))
s.serve_forever()
PY
python3 -I "$tmp/server.py" "$tmp/www" "$tmp/port" &
server=$!
for _ in 1 2 3 4 5 6 7 8 9 10; do [ -s "$tmp/port" ] && break; sleep 0.3; done
APP2IT_RELEASES_URL=http://127.0.0.1:$(cat "$tmp/port")
export APP2IT_RELEASES_URL

# Only the tools the script may rely on, so a real cosign can't take part.
for t in sh uname curl grep awk cut mktemp rm mkdir cp chmod mv cat sha256sum shasum perl; do
  p=$(command -v "$t") && ln -s "$p" "$tmp/tools/$t" || true
done
PATH_CLEAN=$tmp/tools
check() { if ! grep -q "$2" "$tmp/out"; then echo "FAIL $1: no '$2' in:"; cat "$tmp/out"; exit 1; fi; echo "ok $1"; }
go() { env PATH="$PATH_CLEAN" HOME="$tmp/home" "$@" sh "$script" >"$tmp/out" 2>&1; }

go APP2IT_INSTALL_DIR="$tmp/a" && [ -x "$tmp/a/app2it" ] || { cat "$tmp/out"; exit 1; }
check "latest version" "Installed app2it CLI version v9.9.9"
check "says the signature wasn't checked" "Signature not checked"
check "PATH hint" "Add $tmp/a to your PATH"

if go APP2IT_VERSION=v9.9.8 APP2IT_INSTALL_DIR="$tmp/b"; then echo "FAIL installed a tampered file"; exit 1; fi
check "tampered download refused" "doesn't match its checksum"
[ ! -e "$tmp/b/app2it" ] || exit 1

if go APP2IT_VERSION=../../evil APP2IT_INSTALL_DIR="$tmp/b"; then exit 1; fi
check "bad version refused" "not a version"
if go APP2IT_VERSION=v1.2.3 APP2IT_INSTALL_DIR="$tmp/b"; then exit 1; fi
check "missing version refused" "could not download"

printf '#!/bin/sh\necho "bad signature"; exit 1\n' >"$tmp/tools/cosign"; chmod +x "$tmp/tools/cosign"
if go APP2IT_INSTALL_DIR="$tmp/b"; then echo "FAIL ignored a bad signature"; exit 1; fi
check "bad signature refused" "signature check failed"
[ ! -e "$tmp/b/app2it" ] || exit 1
printf '#!/bin/sh\nexit 0\n' >"$tmp/tools/cosign"
go APP2IT_INSTALL_DIR="$tmp/a"
check "good signature, replaces an install" "Signature OK"

rm "$tmp/tools/uname"; printf '#!/bin/sh\necho Plan9\n' >"$tmp/tools/uname"; chmod +x "$tmp/tools/uname"
if go APP2IT_INSTALL_DIR="$tmp/b"; then exit 1; fi
check "other systems refused" "no build for Plan9"
[ -z "$(ls -A "$tmp/a" | grep -v '^app2it$')" ] || { echo "FAIL left files behind"; exit 1; }
echo "install.sh: all checks passed"
