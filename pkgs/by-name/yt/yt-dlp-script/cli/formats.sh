# shellcheck shell=bash

readonly MAX_VIDEO_HEIGHT=1080
readonly AUDIO_QUALITY=0

# Fields: CLI name, base format, requires time range, supports compression,
# force precise video cuts
declare -ar FORMAT_SPECS=(
  $'mp4\tmp4\tfalse\ttrue\tfalse'
  $'mp3\tmp3\tfalse\tfalse\tfalse'
  $'m4a\tm4a\tfalse\tfalse\tfalse'
  $'mp4-cut\tmp4\ttrue\ttrue\ttrue'
  $'mp3-cut\tmp3\ttrue\tfalse\tfalse'
  $'m4a-cut\tm4a\ttrue\tfalse\tfalse'
)

join_by() {
  local separator=$1
  local value
  shift

  (($# > 0)) || return 0
  printf '%s' "$1"
  shift
  for value in "$@"; do
    printf '%s%s' "$separator" "$value"
  done
}

supported_formats() {
  local spec
  local -a names=()

  for spec in "${FORMAT_SPECS[@]}"; do
    names+=("${spec%%$'\t'*}")
  done
  join_by ', ' "${names[@]}"
}

read_format_spec() {
  local spec

  for spec in "${FORMAT_SPECS[@]}"; do
    [[ ${spec%%$'\t'*} == "$1" ]] || continue
    IFS=$'\t' read -r _ "$2" "$3" "$4" "$5" <<<"$spec"
    return 0
  done
  return 1
}

append_format_args() {
  local -n destination=$1
  case $2 in
  mp4) destination+=(--preset-alias mp4 --format-sort "res:$MAX_VIDEO_HEIGHT") ;;
  mp3) destination+=(--preset-alias mp3 --audio-quality "$AUDIO_QUALITY" --embed-thumbnail) ;;
  m4a)
    destination+=(--format 'ba[acodec^=mp4a]/ba/b' --extract-audio --audio-format m4a
      --audio-quality "$AUDIO_QUALITY" --embed-thumbnail)
    ;;
  *) die "No download arguments declared for '$2'." ;;
  esac
}
