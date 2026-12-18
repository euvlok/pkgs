# shellcheck shell=bash

# Fields: root key, yt-dlp browser, display label, relative browser-data path
# Let yt-dlp select the newest profile within each installation
declare -ar BROWSER_PROFILE_SPECS=(
  $'config\tchrome\tGoogle Chrome\tgoogle-chrome'
  $'config\tchromium\tChromium\tchromium'
  $'config\tbrave\tBrave\tBraveSoftware/Brave-Browser'
  $'config\tedge\tMicrosoft Edge\tmicrosoft-edge'
  $'home\tfirefox\tFirefox\t.mozilla/firefox'
  $'config\tfirefox\tFirefox\tmozilla/firefox'
  $'config\tvivaldi\tVivaldi\tvivaldi'
  $'config\topera\tOpera\topera'
  $'config\twhale\tNaver Whale\tnaver-whale'
  $'home\tchrome\tGoogle Chrome\tLibrary/Application Support/Google/Chrome'
  $'home\tchromium\tChromium\tLibrary/Application Support/Chromium'
  $'home\tbrave\tBrave\tLibrary/Application Support/BraveSoftware/Brave-Browser'
  $'home\tedge\tMicrosoft Edge\tLibrary/Application Support/Microsoft Edge'
  $'home\tfirefox\tFirefox\tLibrary/Application Support/Firefox/Profiles'
  $'home\tfirefox\tFirefox\t.var/app/org.mozilla.firefox/config/mozilla/firefox'
  $'home\tfirefox\tFirefox\t.var/app/org.mozilla.firefox/.mozilla/firefox'
  $'home\tfirefox\tFirefox\tsnap/firefox/common/.mozilla/firefox'
  $'home\tsafari\tSafari\tLibrary/Cookies/Cookies.binarycookies'
  $'home\tsafari\tSafari\tLibrary/Containers/com.apple.Safari/Data/Library/Cookies/Cookies.binarycookies'
  $'home\tvivaldi\tVivaldi\tLibrary/Application Support/Vivaldi'
  $'home\topera\tOpera\tLibrary/Application Support/com.operasoftware.Opera'
  $'home\twhale\tNaver Whale\tLibrary/Application Support/Naver/Whale'
)

# yt-dlp knows the stable paths, but needs an explicit path for other
# channels and browser-specific directory overrides
browser_channels() {
  local browser=$1 label=$2 path=$3 suffix
  shift 3
  for suffix in "$@"; do
    [[ -d $path$suffix ]] || continue
    printf '%s:%s\t%s %s\n' "$browser" "$path$suffix" "$label" "${suffix#[- ]}"
  done
}

discover_browser_cookie_candidates() {
  local home=${HOME:-} config=${XDG_CONFIG_HOME:-}
  local spec root_key browser label relative_path root path candidate
  local -A seen=()

  [[ $config == /* ]] || config=${home:+$home/.config}
  for spec in "${BROWSER_PROFILE_SPECS[@]}"; do
    IFS=$'\t' read -r root_key browser label relative_path <<<"$spec"
    case $root_key in
    config) root=$config ;;
    home) root=$home ;;
    esac
    candidate=$browser
    case $root_key:$browser in
    config:chrome | config:chromium)
      # Brave deliberately uses XDG, not Chrome's config override
      if [[ ${CHROME_CONFIG_HOME:-} == /* ]]; then
        root=$CHROME_CONFIG_HOME
        candidate="$browser:$root/$relative_path"
      fi
      ;;
    config:firefox)
      [[ ${MOZ_LEGACY_HOME:-} != 1* ]] || continue
      ;;
    home:firefox)
      # Firefox retains the legacy root on upgrades, even if XDG also exists
      if [[ $relative_path == .mozilla/firefox ]]; then
        candidate="firefox:$home/$relative_path"
      fi
      ;;
    esac
    [[ $root == /* && $root != *[$'\t\n']* && $root != *::* ]] || continue
    path=$root/$relative_path
    if [[ ! -v seen[$browser] && (-d $path || ($browser == safari && -f $path)) ]]; then
      seen[$browser]=1
      printf '%s\t%s\n' "$candidate" "$label"
    fi

    case $root_key:$browser in
    config:chrome) browser_channels chrome "$label" "$path" -beta -unstable -canary ;;
    home:chrome) browser_channels chrome "$label" "$path" ' Beta' ' Dev' ' Canary' ;;
    *:brave) browser_channels brave "$label" "$path" -Beta -Dev -Nightly ;;
    esac
  done
}

passthrough_has_cookie_option() {
  local arg
  for arg in "$@"; do
    case ${arg%%=*} in
    --cookies | --no-cookies | --cookies-from-browser | --no-cookies-from-browser) return 0 ;;
    esac
  done
  return 1
}
