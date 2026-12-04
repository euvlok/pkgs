{
  cacert,
  coreutils,
  gh,
  jq,
  writeShellApplication,
}:

writeShellApplication {
  name = "omp-update";
  runtimeInputs = [
    coreutils
    gh
    jq
  ];

  text = ''
    export SSL_CERT_FILE="''${SSL_CERT_FILE:-${cacert}/etc/ssl/certs/ca-bundle.crt}"
    cd "$(dirname "''${UPDATE_FILE:-pkgs/by-name/om/omp/package.nix}")"

    tmp=$(mktemp ./source.json.XXXXXX)
    trap 'rm -f "$tmp"' EXIT
    gh api repos/can1357/oh-my-pi/releases/latest | jq -e --slurpfile pin source.json '
      def semver: split(".") | map(tonumber);
      def digest($name):
        first(.assets[] | select(.name == $name) | .digest | strings
              | capture("^sha256:(?<hash>[0-9a-f]{64})$").hash)
        // error("missing release digest for \($name)");
      . as $release
      | .tag_name | capture("^v(?<v>[0-9]+\\.[0-9]+\\.[0-9]+)$").v as $version
      | $pin[0] | .version = $version
      | .platforms[] |= (.sha256 = (.asset as $asset | $release | digest($asset)))
      | if (.version | semver) < ($pin[0].version | semver) then error("refusing to downgrade")
        elif .version == $pin[0].version and . != $pin[0] then error("release digest changed")
        else . end
    ' >"$tmp"
    mv "$tmp" source.json
  '';
}
