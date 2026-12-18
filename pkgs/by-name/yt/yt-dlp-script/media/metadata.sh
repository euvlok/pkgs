# shellcheck shell=bash

readonly METADATA_PRINT_TEMPLATE='%(.{duration,upload_date})j'
readonly METADATA_PRINT_WHEN=video

fetch_metadata_with_cookie_spec() {
  local url=$1 cookie_spec=$2 log_file metadata_file status
  local -n extra=$3 metadata_ref=$4 error_ref=$5
  local -a args=("${YT_DLP_BASE_ARGS[@]}")
  if [[ -n $cookie_spec ]]; then
    args+=(--cookies-from-browser "$cookie_spec")
  fi

  # --print-to-file appends and treats even its filename as an output template
  make_temp_file metadata_file
  make_temp_file log_file
  if yt-dlp "${args[@]}" "${extra[@]}" --simulate \
    --print-to-file "$METADATA_PRINT_WHEN:$METADATA_PRINT_TEMPLATE" "${metadata_file//%/%%}" \
    -- "$url" >/dev/null 2>"$log_file"; then
    # shellcheck disable=SC2034
    metadata_ref=$(<"$metadata_file")
    error_ref=''
    return 0
  else
    status=$?
  fi

  error_ref=$(head -n 3 -- "$log_file")
  # Argument errors and signals are not authentication failures
  ((status == 1)) || die "${error_ref:-yt-dlp metadata request failed (status $status).}"
  return 1
}

select_metadata_and_browser_cookies() {
  local url=$1 mode=$2 candidate label fetch_error
  local -n forwarded=$3 selected=$5
  local auto=false
  selected=''
  if passthrough_has_cookie_option "${forwarded[@]}"; then
    log_info 'Using explicit yt-dlp cookie options.'
  else
    case $mode in
    auto) auto=true ;;
    none) ;;
    chrome | chromium)
      # A custom user-data directory does not identify which browser owns it
      selected=$mode
      if [[ $OSTYPE == linux* && ${CHROME_USER_DATA_DIR:-} == /* ]]; then
        [[ -f $CHROME_USER_DATA_DIR/'Local State' ]] || die 'Invalid CHROME_USER_DATA_DIR.'
        selected="$mode:$CHROME_USER_DATA_DIR"
      elif [[ $OSTYPE == linux* && ${CHROME_CONFIG_HOME:-} == /* ]]; then
        local product=$mode
        [[ $mode != chrome ]] || product=google-chrome
        selected="$mode:$CHROME_CONFIG_HOME/$product"
      fi
      ;;
    *) selected=$mode ;;
    esac
  fi

  if fetch_metadata_with_cookie_spec "$url" "$selected" "$3" "$4" fetch_error; then
    return 0
  fi
  [[ -z $fetch_error ]] || log_warning "$fetch_error"
  [[ $auto == true ]] || die 'Failed to fetch video metadata.'

  log_warning 'Anonymous extraction failed; trying installed browsers.'
  while IFS=$'\t' read -r candidate label; do
    if fetch_metadata_with_cookie_spec "$url" "$candidate" "$3" "$4" fetch_error; then
      selected=$candidate
      log_info "Using browser cookies from $label."
      return 0
    fi
    log_warning "$label: ${fetch_error:-extraction failed}"
  done < <(discover_browser_cookie_candidates)
  die 'Failed to fetch video metadata anonymously or with browser cookies.'
}
