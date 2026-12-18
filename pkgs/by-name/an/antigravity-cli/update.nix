{
  cacert,
  coreutils,
  curl,
  jq,
  writeShellApplication,
}:

writeShellApplication {
  name = "antigravity-cli-update";
  runtimeInputs = [
    coreutils
    curl
    jq
  ];

  text = ''
    export SSL_CERT_FILE="''${SSL_CERT_FILE:-${cacert}/etc/ssl/certs/ca-bundle.crt}"
    cd "$(dirname "''${UPDATE_FILE:-pkgs/by-name/an/antigravity-cli/package.nix}")"

    base=https://storage.googleapis.com/antigravity-public/antigravity-cli
    version="''${1:-$(curl -fsSL "$base/latest")}"
    [[ "$version" =~ ^[0-9]+(\.[0-9]+){2}$ ]]
    tmp="$(mktemp ./source.json.XXXXXX)"
    trap 'rm -f "$tmp"' EXIT
    curl -fsSL "$base/$version/manifest.json" | jq -e --slurpfile pin source.json \
      --arg base "$base" --arg version "$version" --arg requested "''${1:-}" '
      def semver: split(".") | map(tonumber);
      # Google can publish another build of the same version
      (.platforms["darwin-arm"].url | split("/")[5] | split("-")[1]) as $build
      | ($base + "/" + $version + "-" + $build) as $release
      | INDEX($pin[0].platforms[][]; .url) as $pinned
      | def asset($target): .platforms[$target]
        | if (.url | startswith($release + "/" + $target + "/")) and
             (.sha512 | test("^[0-9a-f]{128}$"))
          then {url, hash: ("sha512:" + .sha512)}
          else error("invalid release asset: " + $target) end
        | if $pinned[.url] and $pinned[.url].hash != .hash
          then error("checksum changed for " + .url) else . end;
      if .version != $version or ($build | test("^[0-9]+$") | not)
      then error("release version mismatch")
      elif $requested == "" and (.version | semver) < ($pin[0].version | semver)
      then error("refusing to downgrade") else {
        version,
        platforms: {
          "aarch64-darwin": {libSystem: asset("darwin-arm")},
          "aarch64-linux": {glibc: asset("linux-arm"), musl: asset("linux-arm-musl")},
          "x86_64-darwin": {libSystem: asset("darwin-x64")},
          "x86_64-linux": {glibc: asset("linux-x64"), musl: asset("linux-x64-musl")}
        }
      } end
    ' >"$tmp"
    mv "$tmp" source.json
  '';
}
