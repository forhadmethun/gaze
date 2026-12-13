#!/bin/zsh
# installed by Gaze
set -eu
zmodload zsh/mathfunc

usage() {
  cat <<'USAGE'
usage: gaze <command>
  break [seconds]      start a break now
  pause [minutes]      pause (indefinitely without minutes)
  resume               resume
  emergency            end a break at once
  presenting on|off    turn presenting mode on or off
  settings             open Settings
  status               print the scheduler state
  help                 this text
USAGE
}

bad() { usage >&2; exit 2; }
# Only digits ever reach a URL.
num() { [[ $1 =~ ^[0-9]+$ ]] || bad }
go() { /usr/bin/open "__SCHEME__://$1"; }

cmd=${1:-help}
[[ $# -le 2 ]] || bad
case $cmd in
  break|pause)
    if [[ $# -eq 2 ]]; then
      num "$2"
      if [[ $cmd == break ]]; then go "break?seconds=$2"; else go "pause?minutes=$2"; fi
    else
      go $cmd
    fi ;;
  resume|emergency|settings) [[ $# -eq 1 ]] || bad; go $cmd ;;
  presenting)
    case ${2:-} in
      on) go "presenting?on=1" ;;
      off) go "presenting?on=0" ;;
      *) bad ;;
    esac ;;
  status)
    [[ $# -eq 1 ]] || bad
    f="__SUPPORT__/state.json"
    [[ -r $f ]] || { echo "gaze: no state file (is Gaze running?)" >&2; exit 1; }
    unreadable() { echo "gaze: unreadable state file" >&2; exit 1; }
    tag=$(/usr/bin/plutil -extract snapshot.stateTag raw "$f" 2>/dev/null) || unreadable
    active=$(/usr/bin/plutil -extract snapshot.activeWork raw "$f" 2>/dev/null) || unreadable
    due=$(/usr/bin/plutil -extract snapshot.dueAtWork raw "$f" 2>/dev/null) || unreadable
    left=$(( due - active ))
    if [[ $tag == (working|warning|countdown|deferred) ]] && (( left > 0 )); then
      echo "$tag · next break in $(( int(ceil(left / 60.0)) )) min"
    else
      echo "$tag"
    fi ;;
  help) usage ;;
  *) bad ;;
esac
