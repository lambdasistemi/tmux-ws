# The shared smoke of paolino/dev-assets, then what only tmux-ws knows: the
# program serves its web interface, and the DEB and the RPM hold its files.
{ pkgs, sharedSmoke }:
let sharedExe = pkgs.lib.getExe sharedSmoke;
in pkgs.writeShellApplication {
  name = "linux-artifact-smoke";
  runtimeInputs = [
    pkgs.coreutils
    pkgs.cpio
    pkgs.curl
    pkgs.dpkg
    pkgs.findutils
    pkgs.git
    pkgs.gnugrep
    pkgs.rpm
    pkgs.tmux # the program calls it as it starts
  ];
  text = ''
    # every option of the shared smoke takes a value
    artifactsDir=""
    artifactVersion=""
    options=()
    while [ "$#" -gt 0 ]; do
      case "$1" in
        --artifacts-dir) artifactsDir="$2" ;;
        --artifact-version)
          artifactVersion="$2"
          options+=("$1" "$2")
          ;;
        *) options+=("$1" "$2") ;;
      esac
      shift 2
    done
    test -n "$artifactsDir"
    test -n "$artifactVersion"
    # some steps below change folder
    artifactsDir="$(cd "$artifactsDir" && pwd)"

    tmpDir="$(mktemp -d)"
    trap 'rm -rf "$tmpDir"' EXIT

    # the static files a package tree holds, its links resolved inside the tree
    findUi() {
      root="$1"
      staticLink="$(find "$root" -type l -path '*/share/tmux-ws/static' -print -quit)"
      test -n "$staticLink" || {
        echo "artifact smoke: missing share/tmux-ws/static link in $root" >&2
        exit 1
      }
      staticTarget="$(readlink "$staticLink")"
      case "$staticTarget" in
        /*) packagedStatic="$root$staticTarget" ;;
        *) packagedStatic="$(dirname "$staticLink")/$staticTarget" ;;
      esac
      for file in index.html index.js; do
        test -s "$packagedStatic/$file" || {
          echo "artifact smoke: missing share/tmux-ws/static/$file in $root" >&2
          exit 1
        }
      done
    }

    smokeUi() {
      executable="$1"
      destination="$2"
      port="$(shuf -i 20000-40000 -n 1)"
      mkdir -p "$destination/base" "$destination/run"
      (
        cd "$destination/run"
        "$executable" \
          --static-dir "$3" \
          --host 127.0.0.1 \
          --port "$port" \
          --base-dir "$destination/base"
      ) >"$destination/server.log" 2>&1 &
      pid="$!"
      response="$destination/index.html"
      status=1
      for _attempt in 1 2 3 4 5; do
        if curl --silent --show-error --fail \
          --output "$response" "http://127.0.0.1:$port/"; then
          status=0
          break
        fi
        sleep 1
      done
      kill "$pid" 2>/dev/null || true
      wait "$pid" 2>/dev/null || true
      if test "$status" -ne 0; then
        cat "$destination/server.log" >&2
        exit 1
      fi
      grep -Fq '<title>tmux-ws</title>' "$response"
      grep -Fq 'src="index.js' "$response"
    }

    prefix="tmux-ws-$artifactVersion-x86_64-linux"
    (cd "$artifactsDir" && sha256sum --check --strict SHA256SUMS)
    cmp "$artifactsDir/$prefix.AppImage" "$artifactsDir/tmux-ws.AppImage"

    # the shared smoke refuses the AppImage under its second name
    mkdir -p "$tmpDir/shared" "$tmpDir/appimage" "$tmpDir/deb" "$tmpDir/rpm"
    for kind in AppImage deb rpm; do
      cp "$artifactsDir/$prefix.$kind" "$tmpDir/shared/"
    done
    ${sharedExe} --artifacts-dir "$tmpDir/shared" "''${options[@]}"
    cp "$artifactsDir/$prefix.AppImage" "$tmpDir/appimage/tmux-ws.AppImage"
    chmod +x "$tmpDir/appimage/tmux-ws.AppImage"
    (cd "$tmpDir/appimage" && ./tmux-ws.AppImage --appimage-extract >/dev/null)
    root="$tmpDir/appimage/squashfs-root"
    findUi "$root"
    entrypoint="$(readlink "$root/entrypoint")"
    program="$root/''${entrypoint#/}"
    # the program looks for its web files beside itself. The link there names a
    # store path, which the machine running this test need not have, so the
    # server is handed the folder the AppImage holds.
    test -L "$(dirname "$(dirname "$program")")/share/tmux-ws/static" || {
      echo "artifact smoke: the program would not find its web interface" >&2
      exit 1
    }
    smokeUi "$program" "$tmpDir/appimage" "$packagedStatic"

    dpkg-deb -x "$artifactsDir/$prefix.deb" "$tmpDir/deb"
    findUi "$tmpDir/deb"
    (
      cd "$tmpDir/rpm"
      rpm2cpio "$artifactsDir/$prefix.rpm" | cpio -idm --quiet
    )
    findUi "$tmpDir/rpm"
  '';
}
