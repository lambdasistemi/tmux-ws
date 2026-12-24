# The Linux release files of tmux-ws: the AppImage, DEB and RPM of the shared
# packaging of paolino/dev-assets, the AppImage again under the name the
# download links use, and SHA256SUMS over the four. The DEB and the RPM install
# under /opt/tmux-ws, writable by root alone.
{ pkgs, system, mkLinuxArtifacts, bundlers, cabalVersion, devVersion, tmuxWs, }:
let
  mkArtifacts = artifactVersion:
    let
      shared = mkLinuxArtifacts {
        inherit pkgs system bundlers artifactVersion;
        executableName = "tmux-ws";
        version = cabalVersion;
        glibcPackage = tmuxWs;
      };
    in pkgs.runCommand "tmux-ws-linux-artifacts-${artifactVersion}" { } ''
      base=tmux-ws-${artifactVersion}-x86_64-linux
      mkdir -p "$out"
      cp ${shared}/$base.AppImage ${shared}/$base.deb ${shared}/$base.rpm "$out/"
      cp "$out/$base.AppImage" "$out/tmux-ws.AppImage"
      (
        cd "$out"
        sha256sum "$base.AppImage" "$base.deb" "$base.rpm" tmux-ws.AppImage \
          > SHA256SUMS
      )
    '';
in {
  release = mkArtifacts cabalVersion;
  dev = mkArtifacts devVersion;
}
