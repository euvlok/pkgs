# shellcheck shell=bash

TEMP_PATHS=()

cleanup_temp_paths() {
  ((${#TEMP_PATHS[@]})) || return 0
  rm -rf -- "${TEMP_PATHS[@]}"
  TEMP_PATHS=()
}

trap cleanup_temp_paths EXIT

make_temp_file() {
  local -n file_ref=$1
  file_ref=$(mktemp) || die 'Cannot create temporary file.'
  TEMP_PATHS+=("$file_ref")
}

make_temp_dir() {
  local -n dir_ref=$1
  shift
  dir_ref=$(mktemp -d "$@") || die 'Cannot create temporary directory.'
  TEMP_PATHS+=("$dir_ref")
}

change_file_date() {
  local date=$1 path=$2
  if [[ ! $date =~ ^[0-9]{8}$ ]]; then
    log_warning 'No valid upload date; leaving modification time unchanged.'
    return 0
  fi
  touch -chm -t "${date}0000" -- "$path" ||
    log_warning 'Could not set the upload date as modification time.'
}

compress_video() {
  local input=$1 crf=$2 name=${1##*/} stage candidate
  local -n compressed_ref=$3
  local counter=0

  # Stage on the destination filesystem so a failed encode never publishes a
  # partial file, and a competing download cannot be overwritten at rename
  make_temp_dir stage ./.yt-dlp-script.XXXXXXXXXX
  log_info "Compressing video with CRF $crf..."
  ffmpeg -nostdin -hide_banner -n -xerror -abort_on empty_output_stream \
    -i "$input" -map 0:V:0 -map '0:a?' -map_metadata 0 \
    -c:v libx264 -preset slow -crf "$crf" -c:a copy -movflags +faststart \
    "$stage/output.mp4" || die 'Compression failed.'

  name=${name%.*}
  candidate="./$name.mp4"
  while [[ -e $candidate || -L $candidate ]]; do
    candidate="./$name-compressed.mp4"
    if ((counter)); then
      candidate="./$name-compressed-$counter.mp4"
    fi
    ((++counter))
  done
  mv -T --update=none-fail -- "$stage/output.mp4" "$candidate" ||
    die 'Cannot save compressed video.'
  # shellcheck disable=SC2034
  compressed_ref=$candidate
}
