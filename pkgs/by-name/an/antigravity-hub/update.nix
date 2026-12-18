{
  cacert,
  coreutils,
  curl,
  jq,
  nix,
  writeShellApplication,
  yq-go,
}:

writeShellApplication {
  name = "antigravity-hub-update";
  runtimeInputs = [
    coreutils
    curl
    jq
    nix
    yq-go
  ];

  text = ''
    export SSL_CERT_FILE="''${SSL_CERT_FILE:-${cacert}/etc/ssl/certs/ca-bundle.crt}"
    cd "$(dirname "''${UPDATE_FILE:-pkgs/by-name/an/antigravity-hub/package.nix}")"

    manifests=https://antigravity-hub-auto-updater-974169037036.us-central1.run.app/manifest
    base=https://storage.googleapis.com/antigravity-public/antigravity-hub
    mac="$(curl -fsSL "$manifests/latest-arm64-mac.yml" | yq -o=json)"
    linux="$(curl -fsSL "$manifests/latest-x64-linux.yml" | yq -o=json)"
    version="$(jq -er '.version | select(test("^[0-9]+(\\.[0-9]+){2}$"))' <<<"$mac")"
    buildId="$(jq -er '.files[0].url | split("/")[5] | split("-")[1] | select(test("^[0-9]+$"))' <<<"$mac")"
    release="$base/$version-$buildId"
    if [[ "$(jq -r '.files[0].url' <<<"$mac")" != "$release/darwin-arm/Antigravity.zip" ||
          "$(jq -r '.version' <<<"$linux")" != "$version" ||
          "$(jq -r '.files[0].url' <<<"$linux")" != "$release/linux-x64/Antigravity.AppImage" ]]; then
      echo "antigravity-hub: expected matching macOS and Linux releases" >&2
      exit 1
    fi
    zip="$(jq -e '.files[0] | select(.sha512 | test("^[A-Za-z0-9+/]{86}==$"))
      | {url, hash: ("sha512-" + .sha512)}' <<<"$mac")"
    if [[ "$(jq -r '.version + "-" + .buildId' source.json)" == "$version-$buildId" ]]; then
      jq -e --argjson zip "$zip" '
        .platforms["aarch64-darwin"] == $zip or error("macOS release asset changed")
      ' source.json >/dev/null
      exit 0
    fi
    jq -e --arg version "$version" '
      def semver: split(".") | map(tonumber);
      (.version | semver) <= ($version | semver) or error("refusing to downgrade")
    ' source.json >/dev/null

    # The Linux manifest only lists AppImage and deb, not the Nixpkgs tarballs
    linuxAsset() {
      local url="$release/linux-$1/Antigravity.tar.gz"
      nix store prefetch-file --json "$url" | jq -e --arg url "$url" '{url: $url, hash}'
    }
    arm="$(linuxAsset arm)"
    x64="$(linuxAsset x64)"
    tmp="$(mktemp ./source.json.XXXXXX)"
    trap 'rm -f "$tmp"' EXIT
    jq -n --arg version "$version" --arg buildId "$buildId" --argjson zip "$zip" \
      --argjson arm "$arm" --argjson x64 "$x64" '{
        version: $version, buildId: $buildId,
        platforms: {
          "aarch64-darwin": $zip,
          "aarch64-linux": $arm,
          "x86_64-linux": $x64
        }
      }' >"$tmp"
    mv "$tmp" source.json
  '';
}
