{
  _7zz,
  cacert,
  common-updater-scripts,
  coreutils,
  curl,
  jq,
  nixVersions,
  re-plistbuddy,
  repo,
  writeShellApplication,
}:

writeShellApplication {
  name = "aldente-update";
  runtimeInputs = [
    _7zz
    common-updater-scripts
    coreutils
    curl
    jq
    nixVersions.latest
    re-plistbuddy
  ];
  text = ''
    export SSL_CERT_FILE="''${SSL_CERT_FILE:-${cacert}/etc/ssl/certs/ca-bundle.crt}"
    export NIXPKGS_ALLOW_UNFREE=1
    file="''${UPDATE_FILE:-pkgs/by-name/al/aldente/package.nix}"
    pin=$(nix-instantiate --eval --strict --json -E '
      let pkg = (import ./. {}).aldente;
      in { inherit (pkg) upstreamVersion; inherit (pkg.upstreamSrc) outputHash; }
    ')
    current=$(jq -er '.upstreamVersion | select(test("^[0-9]+([.][0-9]+){1,2}$"))' <<<"$pin")
    token="''${GITHUB_TOKEN:-''${GH_TOKEN:-}}"
    release=$(curl -fsSL --max-time 60 --retry 3 \
      ''${token:+-H "Authorization: Bearer $token"} \
      https://api.github.com/repos/${repo}/releases/latest)
    latest=$(jq -er '.tag_name | select(test("^[0-9]+([.][0-9]+){1,2}$"))' <<<"$release")
    url="https://github.com/${repo}/releases/download/$latest/AlDente.dmg"
    digest=$(jq -er --arg url "$url" '
      [.assets[] | select(.name == "AlDente.dmg" and .browser_download_url == $url)]
      | select(length == 1) | .[0].digest | capture("^sha256:(?<hash>[0-9a-f]{64})$").hash
    ' <<<"$release")

    echo "aldente: current=$current latest=$latest"
    if [[ $latest == "$current" ]]; then
      hash=$(nix --extra-experimental-features nix-command hash convert --hash-algo sha256 --to sri "$digest")
      if [[ $hash != "$(jq -er .outputHash <<<"$pin")" ]]; then
        echo "aldente: release digest changed for $current" >&2
        exit 1
      fi
      exit 0
    fi
    if ! printf '%s\n' "$current" "$latest" | sort -VC; then
      echo "aldente: refusing to downgrade" >&2
      exit 1
    fi

    tmp=$(mktemp -d "$(dirname "$file")/.update.XXXXXX")
    trap 'rm -rf "$tmp"' EXIT
    asset=$(nix --extra-experimental-features nix-command store prefetch-file \
      --json --expected-hash "$digest" "$url")
    7zz x -so "$(jq -er .storePath <<<"$asset")" AlDente.app/Contents/Info.plist >"$tmp/Info.plist"
    version=$(PlistBuddy -c 'Print :CFBundleShortVersionString' "$tmp/Info.plist")
    if [[ $version != "$latest" ]]; then
      echo "aldente: release $latest contains app version $version" >&2
      exit 1
    fi

    cp "$file" "$tmp/package.nix"
    update-source-version aldente "$latest" "$(jq -er .hash <<<"$asset")" \
      --version-key=upstreamVersion --source-key=upstreamSrc --file="$tmp/package.nix"
    mv "$tmp/package.nix" "$file"
  '';
}
