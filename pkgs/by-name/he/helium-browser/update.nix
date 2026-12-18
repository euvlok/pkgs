{
  cacert,
  coreutils,
  gh,
  jq,
  writeShellApplication,
}:

writeShellApplication {
  name = "helium-browser-update";

  runtimeInputs = [
    coreutils
    gh
    jq
  ];

  text = ''
    export SSL_CERT_FILE="''${SSL_CERT_FILE:-${cacert}/etc/ssl/certs/ca-bundle.crt}"

    cd "$(dirname "''${UPDATE_FILE:-pkgs/by-name/he/helium-browser/package.nix}")"

    source_tmp="$(mktemp ./source.json.XXXXXX)"
    trap 'rm -f "$source_tmp"' EXIT

    # Linux and macOS can publish stable releases at different times
    mac="$(gh api repos/imputnet/helium-macos/releases/latest)"
    linux="$(gh api repos/imputnet/helium-linux/releases/latest)"
    jq -e --argjson mac "$mac" --argjson linux "$linux" '
      def semver: split(".") | map(tonumber);
      def update($release):
        .version as $old | $release.tag_name as $version
        | if ($version | test("^[0-9]+([.][0-9]+)+$") | not)
          then error("invalid release version: " + $version)
          elif ($version | semver) < ($old | semver)
          then error("refusing to downgrade " + .url)
          else . end
        | (.url | split($old) | join($version)) as $url
        | [$release.assets[] | select(.browser_download_url == $url)] as $assets
        | if ($assets | length) != 1 or ($assets[0].digest // "" | test("^sha256:[a-f0-9]{64}$") | not)
          then error("missing asset or SHA-256 digest: " + $url)
          elif .url == $url and .hash != $assets[0].digest
          then error("SHA-256 changed for " + $url)
          else {version: $version, url: $url, hash: $assets[0].digest} end;
      .platforms["aarch64-darwin"] |= update($mac)
      | (.platforms["aarch64-linux"], .platforms["x86_64-linux"]) |= update($linux)
    ' source.json >"$source_tmp"
    mv "$source_tmp" source.json
  '';
}
