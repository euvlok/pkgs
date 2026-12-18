# shellcheck shell=bash

# Bound the leading field so even hours fit in signed 64-bit microseconds
readonly TIMESTAMP='-?[0-9]{1,9}(:[0-5]?[0-9]){0,2}([.][0-9]{1,6})?'
readonly TIME_RANGE="^($TIMESTAMP)?-($TIMESTAMP|inf|infinite)?$"

split_time_range() {
  local -n start_ref=$2 end_ref=$3
  [[ $1 =~ $TIME_RANGE && $1 != - ]] || return 1
  # Each timestamp has two internal capture groups
  # shellcheck disable=SC2034
  start_ref=${BASH_REMATCH[1]:-0}
  end_ref=${BASH_REMATCH[4]:-inf}
  if [[ $end_ref == infinite ]]; then
    end_ref=inf
  fi
}

# Only called with validated, unsigned fields. Explicit radix avoids octal
# interpretation of padded timestamps such as 08:09
parse_time_us() {
  local -n result=$2
  local field fraction='' seconds=0
  local -a fields
  IFS=: read -ra fields <<<"${1%%.*}"
  for field in "${fields[@]}"; do
    seconds=$((seconds * 60 + 10#$field))
  done
  if [[ $1 == *.* ]]; then
    fraction=${1#*.}
  fi
  fraction+='000000'
  # shellcheck disable=SC2034
  result=$((seconds * 1000000 + 10#${fraction:0:6}))
}

validate_time_range() {
  local range=$1 duration=$2 start end start_us end_us duration_us=''
  split_time_range "$range" start end ||
    die "Invalid time range '$range'. Expected START-END, -END or START-."

  if [[ $duration =~ ^[0-9]{1,12}([.][0-9]+)?$ ]]; then
    parse_time_us "$duration" duration_us
  fi
  if [[ $start == -* || $end == -* ]]; then
    [[ -n $duration_us ]] || die 'Negative timestamps require a known video duration.'
  fi

  parse_time_us "${start#-}" start_us
  if [[ $start == -* && $start_us != 0 ]]; then
    start_us=$((duration_us - start_us))
  fi
  if [[ $end == inf ]]; then
    [[ -n $duration_us ]] || return 0
    end_us=$duration_us
  else
    parse_time_us "${end#-}" end_us
    if [[ $end == -* && $end_us != 0 ]]; then
      end_us=$((duration_us - end_us))
    fi
  fi

  ((start_us >= 0 && end_us >= 0)) || die "Range '$range' starts or ends before the video."
  ((start_us < end_us)) || die "Range '$range' must start before it ends."
  [[ -z $duration_us ]] || ((end_us <= duration_us)) ||
    die "Range '$range' exceeds the video duration of ${duration}s."
}
