#!/usr/bin/env nix-shell
#! nix-shell -i bash shell.nix
# shellcheck shell=bash source-path=SCRIPTDIR

set -euo pipefail
shopt -s inherit_errexit

script=$(realpath -e -- "${BASH_SOURCE[0]}")
readonly script_dir=${script%/*}
source "$script_dir/cli/formats.sh"
source "$script_dir/cli/ranges.sh"
source "$script_dir/media/browsers.sh"
source "$script_dir/media/files.sh"
source "$script_dir/media/metadata.sh"
source "$script_dir/media/download.sh"

readonly PROGRAM_NAME=${YT_DLP_SCRIPT_NAME:-${0##*/}}
readonly DEFAULT_CRF=26
readonly MAX_FILENAME_LENGTH=220
readonly -a YT_DLP_BASE_ARGS=(--ignore-config --no-playlist --abort-on-error)

log_info() {
  printf '[info] %s\n' "$*" >&2
}

log_warning() {
  printf '[warning] %s\n' "$*" >&2
}

die() {
  printf '[error] %s\n' "$*" >&2
  exit 1
}

usage() {
  cat <<EOF
Usage: $PROGRAM_NAME FORMAT URL [TIME_RANGE] [OPTIONS] [-- YT_DLP_ARGS...]

Formats: $(supported_formats)

A -cut format requires a range: START-END, -END or START-.
Use seconds, MM:SS or HH:MM:SS with up to six fractional digits.
Negative times count back from the end and require a known duration.

Options:
  --compress              Re-encode MP4 video as H.264, preserving audio
  --crf N                 Compression quality, 0-51 (default $DEFAULT_CRF; lower is better)
  --no-browser-cookies    Do not try installed browsers after anonymous failure
  --browser-cookies SPEC  Use yt-dlp's BROWSER[+KEYRING][:PROFILE][::CONTAINER]
  -h, --help              Show this help

Automatic fallback tries installed browsers, including Chrome and Brave channels.
On Linux, use --browser-cookies chrome or chromium for CHROME_USER_DATA_DIR.
Explicit yt-dlp cookie options after -- take precedence over browser selection.

Examples:
  $PROGRAM_NAME mp4 'https://example.invalid/video' --compress --crf 22
  $PROGRAM_NAME mp3-cut 'https://example.invalid/video' 00:30-01:00
  $PROGRAM_NAME mp4-cut 'https://example.invalid/video' -15- --no-browser-cookies
  $PROGRAM_NAME m4a 'https://example.invalid/video' -- --cookies-from-browser firefox
EOF
}

main() {
  local format url range='' browser=auto compress=false crf=''
  local base_format requires_time_range supports_compression force_precise_cuts
  local metadata fields duration upload_date selected_browser
  local template temp_dir downloaded compressed
  local -a passthrough=() args=()

  if (($# == 0)); then
    usage >&2
    return 2
  fi
  case $1 in
  -h | --help)
    usage
    return 0
    ;;
  esac
  (($# >= 2)) || die 'Missing required FORMAT and URL arguments.'
  format=$1 url=$2
  shift 2
  read_format_spec "$format" base_format requires_time_range supports_compression force_precise_cuts ||
    die "Invalid format '$format'. Must be one of: $(supported_formats)."
  [[ $url == *[![:space:]]* && $url != --* ]] || die 'Missing URL.'

  while (($#)); do
    case $1 in
    --)
      shift
      passthrough=("$@")
      break
      ;;
    --compress) compress=true ;;
    --crf | --crf=*)
      if [[ $1 == --crf ]]; then
        shift
        crf=${1-}
      else
        crf=${1#*=}
      fi
      [[ $crf =~ ^0*([0-9]{1,2})$ ]] || die 'Expected an integer from 0 to 51 for --crf.'
      crf=$((10#${BASH_REMATCH[1]}))
      ((crf <= 51)) || die 'Expected an integer from 0 to 51 for --crf.'
      ;;
    --no-browser-cookies) browser=none ;;
    --browser-cookies | --browser-cookies=*)
      if [[ $1 == --browser-cookies ]]; then
        shift
        browser=${1-}
      else
        browser=${1#*=}
      fi
      [[ $browser == [[:alpha:]]* ]] || die 'Missing or invalid --browser-cookies specification.'
      ;;
    *)
      [[ -z $range && $1 =~ $TIME_RANGE && $1 != - ]] ||
        die "Unexpected argument '$1'. Expected a time range or yt-dlp options after --."
      range=$1
      ;;
    esac
    shift
  done

  [[ $requires_time_range == false || -n $range ]] || die 'Missing time range for a -cut format.'
  [[ $compress == false || $supports_compression == true ]] || die '--compress requires an MP4 format.'
  [[ -z $crf || $compress == true ]] || die '--crf requires --compress.'

  select_metadata_and_browser_cookies "$url" "$browser" passthrough metadata selected_browser
  # --no-playlist still allows playlist-only URLs. Never mix the metadata of
  # multiple entries or date a file using another entry's upload date
  fields=$(jq -ser 'select(length == 1) | .[0] | objects |
    [(.duration | numbers) // "unknown", (.upload_date | strings) // "unknown"] | @tsv' <<<"$metadata") ||
    die 'Expected metadata for exactly one video.'
  IFS=$'\t' read -r duration upload_date <<<"$fields"

  args=("${YT_DLP_BASE_ARGS[@]}" --abort-on-unavailable-fragments --trim-filenames "$MAX_FILENAME_LENGTH")
  if [[ -n $selected_browser ]]; then
    args+=(--cookies-from-browser "$selected_browser")
  fi
  append_format_args args "$base_format"
  args+=(--embed-metadata)
  if [[ -t 2 ]]; then
    args+=(--console-title)
  fi
  template='%(display_id,id)s'
  if [[ -n $range ]]; then
    validate_time_range "$range" "$duration"
    args+=(--download-sections "*$range")
    if [[ $force_precise_cuts == true ]]; then
      args+=(--force-keyframes-at-cuts)
    fi
    template+="-${range//:/_}"
  fi
  if [[ $compress == true ]]; then
    make_temp_dir temp_dir
    template="${temp_dir//%/%%}/$template"
  fi
  download_media "$url" downloaded "${args[@]}" --output "$template.%(ext)s" \
    --no-simulate "${passthrough[@]}"
  if [[ -z $downloaded ]]; then
    [[ $compress == false ]] || die 'yt-dlp did not report a media file to compress.'
    return 0
  fi
  if [[ $compress == true ]]; then
    compress_video "$downloaded" "${crf:-$DEFAULT_CRF}" compressed
    downloaded=$compressed
  fi
  change_file_date "$upload_date" "$downloaded"
  log_info "Saved $downloaded"
}

if [[ ${BASH_SOURCE[0]} == "$0" ]]; then
  main "$@"
fi
