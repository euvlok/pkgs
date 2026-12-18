{
  cacert,
  coreutils,
  curl,
  jq,
  writeShellApplication,
}:

writeShellApplication {
  name = "claude-code-update";

  runtimeInputs = [
    coreutils
    curl
    jq
  ];

  text = ''
    export SSL_CERT_FILE="''${SSL_CERT_FILE:-${cacert}/etc/ssl/certs/ca-bundle.crt}"

    cd "$(dirname "''${UPDATE_FILE:-pkgs/by-name/cl/claude-code/package.nix}")"

    BASE_URL="https://downloads.claude.ai/claude-code-releases"

    VERSION="''${1:-$(curl -fsSL "$BASE_URL/latest")}"
    [[ "$VERSION" =~ ^[0-9]+(\.[0-9]+){2}$ ]]

    source_tmp="$(mktemp ./source.json.XXXXXX)"
    trap 'rm -f "$source_tmp"' EXIT
    curl -fsSL "$BASE_URL/$VERSION/manifest.zst.json" --output "$source_tmp"
    jq -e --slurpfile pin source.json --arg version "$VERSION" --arg requested "''${1:-}" '
      def semver: split(".") | map(tonumber);
      $pin[0] as $old
      | if .version != $version then error("release version mismatch")
        elif $requested == "" and (.version | semver) < ($old.version | semver)
        then error("refusing to downgrade")
        elif ($old.platforms | keys) - (.platforms | keys) != []
        then error("release is missing a pinned platform")
        else all(.platforms | to_entries[];
          .key as $target | .value
          | .binary == (if $target | startswith("win32-") then "claude.exe.zst" else "claude.zst" end)
            and (.checksum | test("^[a-f0-9]{64}$"))
            and ($old.version != $version or .checksum == $old.platforms[$target].checksum)
            or error("invalid or changed release asset: " + $target))
        end
    ' "$source_tmp" >/dev/null
    mv "$source_tmp" source.json
  '';
}
