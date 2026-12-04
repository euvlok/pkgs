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
    tmp="$(mktemp ./source.json.XXXXXX)"
    trap 'rm -f "$tmp"' EXIT
    curl -fsSL "$base/$version/manifest.json" | jq -e --arg base "$base" --arg version "$version" '
      def asset($target): .platforms[$target]
        | if (.url | startswith($base + "/" + $version + "-")) and
             (.sha512 | test("^[0-9a-f]{128}$"))
          then {url, hash: ("sha512:" + .sha512)}
          else error("invalid release asset: " + $target) end;
      if .version != $version then error("release version mismatch") else {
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
