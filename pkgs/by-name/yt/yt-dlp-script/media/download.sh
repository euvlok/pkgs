# shellcheck shell=bash

download_media() {
  local url=$1 path_file
  local -n downloaded_ref=$2
  local -a paths=()
  shift 2

  make_temp_file path_file
  # Never echo the command line: arguments can include tokens and passwords
  yt-dlp "$@" --print-to-file after_move:filepath "${path_file//%/%%}" -- "$url" ||
    die 'yt-dlp download failed.'

  # Simulation, --skip-download and stdout streaming have no after_move file
  mapfile -tn 2 paths <"$path_file"
  ((${#paths[@]} <= 1)) || die 'Expected at most one downloaded media path.'
  downloaded_ref=${paths[0]-}
  [[ -z $downloaded_ref || (-f $downloaded_ref && ! -L $downloaded_ref) ]] ||
    die 'Downloaded media file not found.'
}
