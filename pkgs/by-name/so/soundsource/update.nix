{
  cacert,
  common-updater-scripts,
  coreutils,
  curl,
  diffutils,
  gnused,
  jq,
  nixVersions,
  openssl,
  re-plistbuddy,
  writeShellApplication,
}:

writeShellApplication {
  name = "soundsource-update";
  runtimeInputs = [
    common-updater-scripts
    coreutils
    curl
    diffutils
    gnused
    jq
    nixVersions.latest
    openssl
    re-plistbuddy
  ];
  text = ''
    export SSL_CERT_FILE="''${SSL_CERT_FILE:-${cacert}/etc/ssl/certs/ca-bundle.crt}"
    export NIXPKGS_ALLOW_UNFREE=1
    file="''${UPDATE_FILE:-pkgs/by-name/so/soundsource/package.nix}"
    download=https://cdn.rogueamoeba.com/soundsource/download/SoundSource.zip
    wayback=https://web.archive.org
    current=$(nix-instantiate --eval --strict -A soundsource.upstreamVersion |
      jq -er 'select(test("^[0-9]+[.][0-9]+[.][0-9]+$"))')
    latest=$(
      curl -fsSL --max-time 60 --retry 3 'https://rogueamoeba.com/support/releasenotes/?product=SoundSource' |
        sed -nE 's/.*class="release-version".*>([0-9]+\.[0-9]+\.[0-9]+)<.*/\1/p' |
        sed -n '1p'
    )
    if [[ -z $latest ]]; then
      echo "soundsource: no version in release notes" >&2
      exit 1
    fi
    echo "soundsource: current=$current latest=$latest"
    if [[ $latest == "$current" ]]; then exit 0; fi
    if ! printf '%s\n' "$current" "$latest" | sort -VC; then
      echo "soundsource: refusing to downgrade" >&2
      exit 1
    fi

    tmp=$(mktemp -d "$(dirname "$file")/.update.XXXXXX")
    trap 'rm -rf "$tmp"' EXIT
    zip=$(realpath "$tmp")/SoundSource.zip
    curl -fsSL --max-time 180 --retry 3 "$download" -o "$zip"
    app=$(nix --extra-experimental-features nix-command store prefetch-file --unpack --json "file://$zip")
    version=$(PlistBuddy -c 'Print :CFBundleShortVersionString' "$(jq -er .storePath <<<"$app")/Contents/Info.plist")
    if [[ $version != "$latest" ]]; then
      echo "soundsource: release notes report $latest but the download contains $version" >&2
      exit 1
    fi

    # CDX indexes the rolling ZIP by base32 SHA-1. Compare bytes before pinning
    digest=$(openssl dgst -sha1 -binary "$zip" | base32 | tr -d '\n=')
    timestamp=$(
      curl -fsSL --max-time 60 --retry 3 -G "$wayback/cdx/search/cdx" \
        --data-urlencode "url=$download" --data-urlencode 'output=json' \
        --data-urlencode 'fl=timestamp,digest' --data-urlencode 'filter=statuscode:200' \
        --data-urlencode "filter=digest:^''${digest}$" --data-urlencode 'limit=-1' |
        jq -er --arg digest "$digest" '
          if . == [] or . == [["timestamp", "digest"]] then ""
          elif . == [["timestamp", "digest"], [.[1][0], $digest]]
            and (.[1][0] | test("^[0-9]{14}$")) then .[1][0]
          else error("unexpected CDX response") end
        '
    )

    save_capture() {
      local job status poll
      job=$(
        curl -fsSL --max-time 90 --data-urlencode "url=$download" "$wayback/save/$download" |
          sed -nE 's/.*spn\.watchJob\("([A-Za-z0-9_-]+)".*/\1/p'
      ) || return 1
      [[ $job =~ ^[A-Za-z0-9_-]+$ ]] || return 1
      for ((poll = 1; poll <= 100; poll++)); do
        status=$(curl -fsSL --max-time 60 "$wayback/save/status/$job") || status=""
        case $(jq -r '.status' <<<"$status") in
          success) jq -er '.timestamp | select(test("^[0-9]{14}$"))' <<<"$status"; return ;;
          error) jq -r '.message' <<<"$status" >&2; return 1 ;;
        esac
        sleep 6
      done
      return 1
    }

    if [[ -z $timestamp ]]; then
      for attempt in 1 2 3; do
        echo "soundsource: submitting Wayback capture (attempt $attempt/3)"
        if timestamp=$(save_capture); then break; fi
        if ((attempt < 3)); then sleep 6; fi
      done
      if [[ -z $timestamp ]]; then
        echo "soundsource: could not archive $latest" >&2
        exit 1
      fi
    fi

    # Newly completed captures can take a moment to become available
    snapshot="$wayback/web/''${timestamp}id_/$download"
    curl -fsSL --max-time 180 --retry 9 --retry-all-errors --retry-delay 6 "$snapshot" -o "$tmp/archive.zip"
    if ! cmp -s "$zip" "$tmp/archive.zip"; then
      echo "soundsource: archived ZIP differs from the verified rolling download" >&2
      exit 1
    fi

    cp "$file" "$tmp/package.nix"
    update-source-version soundsource "$latest" "$(jq -er .hash <<<"$app")" "$snapshot" \
      --version-key=upstreamVersion --source-key=upstreamSrc --file="$tmp/package.nix"
    mv "$tmp/package.nix" "$file"
  '';
}
