{
  cacert,
  coreutils,
  gh,
  jq,
  lib,
  writeShellApplication,
  pname,
  repo,
  pinFile ? "source.json",
  tagPrefix ? "v",
  nightly ? false,
  searchReleases ? nightly,
  extraInputs ? [ ],
  beforeCommit ? "",
}:
let
  endpoint = if searchReleases then "releases?per_page=30" else "releases/latest";
  pattern = "^${tagPrefix}(?<version>[0-9]+[.][0-9]+[.][0-9]+${lib.optionalString nightly "-nightly[.][0-9]{8}[.][0-9]+"})$";
in
writeShellApplication {
  name = "${pname}-update";
  runtimeInputs = [
    coreutils
    gh
    jq
  ]
  ++ extraInputs;
  text = ''
    export SSL_CERT_FILE="''${SSL_CERT_FILE:-${cacert}/etc/ssl/certs/ca-bundle.crt}"
    cd "$(dirname "''${UPDATE_FILE:-pkgs/by-name/${builtins.substring 0 2 pname}/${pname}/package.nix}")"

    tmp=$(mktemp -d ./.update.XXXXXX)
    trap 'rm -rf "$tmp"' EXIT
    gh api 'repos/${repo}/${endpoint}' | jq -e --slurpfile pin ${pinFile} --arg pattern '${pattern}' '
      def version: .tag_name | capture($pattern).version;
      def semver: split("-nightly.") | map(split(".") | map(tonumber));
      def digest($name):
        first(.assets[] | select(.name == $name) | .digest | strings
              | capture("^sha256:(?<hash>[0-9a-f]{64})$").hash)
        // error("missing release digest for \($name)");
      def renamed($version): split($pin[0].version) | join($version);
      # Some tags ship only a subset of the supported platforms
      ${
        if searchReleases then
          ''
            ([.[] | select(.draft == false${lib.optionalString (!nightly) " and .prerelease == false"})
              | version as $v
              | [.assets[].name] as $available
              | select(all($pin[0] | .. | objects | .asset? // empty;
                           (renamed($v) as $name | $available | index($name) != null)))]
              | max_by(version | semver)
              // error("no complete release matching \($pattern)"))
          ''
        else
          "."
      } as $release
      | ($release | version // error("unexpected release tag: \(.tag_name)")) as $version
      | $pin[0] | .version = $version
      | walk(if type == "object" and has("asset") then
               .asset |= renamed($version)
               | .sha256 = (.asset as $asset | $release | digest($asset))
             else . end)
      | if (.version | semver) < ($pin[0].version | semver) then error("refusing to downgrade")
        elif . == $pin[0] then halt
        elif .version == $pin[0].version then error("release digest changed")
        else . end
    ' >"$tmp/${pinFile}"
    [[ -s "$tmp/${pinFile}" ]] || exit 0
    ${beforeCommit}
    mv "$tmp/${pinFile}" ${pinFile}
  '';
}
