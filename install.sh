#!/usr/bin/env bash
# Bonfires for Claude Code: setup, and on/off per folder.
#
#   install.sh [setup] [--marketplace M] [--endpoint URL] [--mode folders|everywhere]
#                      [--here yes|no] [--key-stdin]
#   install.sh on | off | everywhere | folders
#
# Env: BONFIRES_MARKETPLACE, BONFIRES_ENDPOINT, BONFIRES_MODE, BONFIRES_HERE, BONFIRES_KEY.
# Questions are read from /dev/tty, so `curl ... | bash -s -- ...` works. (--key-stdin does not work when the script
# itself comes in on stdin: use the hidden prompt or BONFIRES_KEY there.)
set -euo pipefail

PLUGIN_ID="bonfires@bonfires"
FLOOR="2.1.312"
SWITCH=".claude/settings.local.json" # the folder's own switch, and the line that hides it from git
RUNNING="(sessions already running keep sending until /reload-plugins or a restart)"
# This script's own file. Read at top level: under `curl … | bash -s` it is unset here (inside a function it would read
# "main", and a file of that name in the folder is not this script).
SELF_FILE=${BASH_SOURCE[0]:-}
KEY_FROM_ENV=${BONFIRES_KEY:-}
unset BONFIRES_KEY # read once: no claude call below inherits it

die() {
  printf 'bonfires: %s\n' "$*" >&2
  exit 1
}

warn() { printf 'bonfires: %s\n' "$*" >&2; }

have_tty() { { : </dev/tty; } 2>/dev/null; }

trim() {
  local s=$1
  s="${s#"${s%%[![:space:]]*}"}"
  s="${s%"${s##*[![:space:]]}"}"
  printf '%s' "$s"
}

json_escape() {
  local s=$1
  s="${s//\\/\\\\}"
  s="${s//\"/\\\"}"
  printf '%s' "$s"
}

sq() { # shell-quote: 'it'\''s'
  local s=${1//\'/\'\\\'\'}
  printf "'%s'" "$s"
}

check_claude() {
  command -v claude >/dev/null 2>&1 || die "Claude Code $FLOOR or later is needed, and 'claude' was not found. Install it, then run this again."
  local out first
  out=$(claude --version 2>/dev/null) || die "could not run 'claude --version'; Claude Code $FLOOR or later is needed."
  first=${out%%$'\n'*}
  first=${first%% *}
  if [[ ! $first =~ ^[0-9]+(\.[0-9]+)*$ || $(printf '%s\n%s\n' "$FLOOR" "$first" | sort -V | head -n1) != "$FLOOR" ]]; then
    die "Claude Code $FLOOR or later is needed ('claude --version' says '$first'). Run 'claude update' first."
  fi
}

# The bonfires entry of `claude plugin marketplace list --json`, a flat object on one line ("" when there is none).
marketplace_entry() {
  local listing whole obj
  listing=$(claude plugin marketplace list --json </dev/null 2>/dev/null) || return 0
  listing=${listing//$'\n'/ }
  while [[ $listing =~ \{([^{}]*)\} ]]; do
    whole=${BASH_REMATCH[0]} obj=${BASH_REMATCH[1]}
    if [[ $obj =~ \"name\"[[:space:]]*:[[:space:]]*\"bonfires\" ]]; then
      printf '%s' "$obj"
      return 0
    fi
    listing=${listing#*"$whole"}
  done
}

json_field() { # $1 = a flat JSON object, $2 = key -> its string value, unescaped ("" when absent)
  local re="\"$2\"[[:space:]]*:[[:space:]]*\"(([^\"\\\\]|\\\\.)*)\"" v
  [[ $1 =~ $re ]] || return 0
  v=${BASH_REMATCH[1]}
  v=${v//\\\\/$'\x01'}
  v=${v//\\\"/\"}
  v=${v//\\\//\/}
  printf '%s' "${v//$'\x01'/\\}"
}

on_cmd() { # how to turn Bonfires on in a folder
  local cmd
  cmd=$(later)
  if [[ -n $cmd ]]; then printf '%s on' "$cmd"; else printf 'claude plugin enable %s --scope local' "$PLUGIN_ID"; fi
}

# How to run this script later: from the marketplace's folder (where `marketplace update` keeps it current; a published
# repo's clone or a directory marketplace itself), else the file being run. Empty when neither is known.
later() {
  local loc
  loc=$(json_field "$(marketplace_entry)" installLocation)
  if [[ -n $loc && -f $loc/install.sh ]]; then
    printf 'bash %s' "$(sq "$loc/install.sh")"
  elif [[ -n $SELF_FILE && -f $SELF_FILE ]]; then
    printf 'bash %s' "$(sq "$(cd "$(dirname "$SELF_FILE")" && pwd -P)/$(basename "$SELF_FILE")")"
  fi
}

# "This folder": the main checkout when inside git (covers subfolders and worktrees), else the current folder.
COMMON_DIR=""
FOLDER=""
resolve_folder() {
  local gcd=""
  COMMON_DIR=""
  FOLDER=$PWD
  gcd=$(git rev-parse --git-common-dir 2>/dev/null) || gcd=""
  if [[ -n $gcd ]] && COMMON_DIR=$(cd "$gcd" 2>/dev/null && pwd -P); then
    if [[ $(basename "$COMMON_DIR") == .git ]]; then
      FOLDER=$(dirname "$COMMON_DIR")
    else # a submodule or a --separate-git-dir repo: the git dir is not inside the checkout
      FOLDER=$(git rev-parse --show-toplevel 2>/dev/null) || FOLDER=$PWD
    fi
  else
    COMMON_DIR=""
  fi
}

# A committed switch file would turn Bonfires on for everyone who clones the repo; info/exclude cannot hide it.
refuse_if_committed() {
  [[ -n $COMMON_DIR ]] || return 0
  if (cd "$FOLDER" && git ls-files --error-unmatch "$SWITCH") >/dev/null 2>&1; then
    die "$FOLDER/$SWITCH is committed, so turning Bonfires on would turn it on for everyone who clones the repo. Untrack it first (git rm --cached $SWITCH); nothing was changed."
  fi
}

hide_from_git() {
  [[ -n $COMMON_DIR ]] || return 0
  if (cd "$FOLDER" && git check-ignore -q "$SWITCH") 2>/dev/null; then return 0; fi
  local f="$COMMON_DIR/info/exclude"
  if [[ -f $f ]] && grep -qxF "$SWITCH" "$f"; then return 0; fi
  mkdir -p "$COMMON_DIR/info"
  if [[ -s $f && -n $(tail -c1 "$f") ]]; then printf '\n' >>"$f"; fi # a merged line would un-exclude the file
  printf '%s\n' "$SWITCH" >>"$f"
}

# Run claude plugin enable|disable. CHANGED=1 when the CLI wrote it, 0 when it was already so; anything else dies.
CHANGED=0
toggle() { # verb scope dir
  local out
  if out=$(cd "$3" && claude plugin "$1" "$PLUGIN_ID" --scope "$2" --json </dev/null 2>&1); then
    CHANGED=1
    return 0
  fi
  if [[ $out =~ \"failureCode\"[[:space:]]*:[[:space:]]*\"already_in_goal_state\" ]]; then
    CHANGED=0
    return 0
  fi
  die "could not $1 Bonfires at $2 scope in $3"
}

enabled_in() { # file -> is Bonfires switched on there?
  [[ -f $1 ]] && grep -Eq "\"$PLUGIN_ID\"[[:space:]]*:[[:space:]]*true" "$1"
}

turn_on_here() {
  resolve_folder
  refuse_if_committed
  hide_from_git
  toggle enable local "$FOLDER"
  if ((CHANGED)) || enabled_in "$FOLDER/$SWITCH"; then
    printf 'Bonfires is on in %s\n' "$FOLDER"
  elif enabled_in "${CLAUDE_CONFIG_DIR:-$HOME/.claude}/settings.json"; then
    # The CLI compares with the effective state, so nothing was written here: a later `folders` would turn this off.
    printf 'Bonfires is already on in every folder, so nothing changed in %s. If you switch to folders later, run this here again after switching to keep it on here: %s\n' "$FOLDER" "$(on_cmd)"
  else
    printf 'Bonfires is already on in %s: a settings file other than your own switch turns it on there (such as a committed .claude/settings.json).\n' "$FOLDER"
  fi
}

turn_off_here() {
  resolve_folder
  toggle disable local "$FOLDER"
  printf 'Bonfires is off in %s (run /reload-plugins in a running session to stop it there)\n' "$FOLDER"
}

user_scope() { toggle "$1" user "$PWD"; } # enable|disable

# Is this option listed as set in `claude plugin configure --json`? ($1 = the json, $2 = name)
option_set() { [[ $1 =~ \"configured\"[[:space:]]*:[[:space:]]*\[[^]]*\"$2\" ]]; }

# Does the marketplace entry ($1) come from --marketplace ($2)? A directory may be given relative or with a slash.
same_source() {
  local have
  have=$(json_field "$1" repo)
  [[ -n $have ]] || have=$(json_field "$1" path)
  [[ -n $have ]] || have=$(json_field "$1" url)
  [[ -z $have || $have == "$2" ]] && return 0
  [[ -d $2 ]] && [[ $have == "$(cd "$2" && pwd)" || $have == "$(cd "$2" && pwd -P)" ]]
}

ask() { # prompt -> answer on stdout, from /dev/tty
  local a=""
  printf '%s ' "$1" >/dev/tty
  IFS= read -r a </dev/tty || true
  printf '%s' "$a"
}

print_later() {
  local cmd
  cmd=$(later)
  if [[ -n $cmd ]]; then
    printf 'To change it later, run one of these in the folder:\n'
    printf '  %s on\n  %s off\n  %s everywhere\n  %s folders\n' "$cmd" "$cmd" "$cmd" "$cmd"
    printf 'on and off are for that folder (/bonfires:off works inside Claude Code too); everywhere and folders switch the default.\n'
    printf 'Or with Claude Code itself, in the folder: claude plugin enable %s --scope local\n' "$PLUGIN_ID"
  else
    printf 'To turn it on in a folder, run this there: claude plugin enable %s --scope local\n' "$PLUGIN_ID"
    printf 'To turn it off there: /bonfires:off inside Claude Code, or claude plugin disable %s --scope local\n' "$PLUGIN_ID"
  fi
}

setup() {
  local marketplace=${BONFIRES_MARKETPLACE:-Bonfires-ai/claude-code-plugin}
  local endpoint=${BONFIRES_ENDPOINT:-} mode=${BONFIRES_MODE:-} here=${BONFIRES_HERE:-} key=$KEY_FROM_ENV
  local key_stdin=0
  while (($#)); do
    case $1 in
      --marketplace) marketplace=${2:?--marketplace needs a value}; shift 2 ;;
      --endpoint) endpoint=${2:?--endpoint needs a value}; shift 2 ;;
      --mode) mode=${2:?--mode needs a value}; shift 2 ;;
      --here) here=${2:?--here needs a value}; shift 2 ;;
      --key-stdin) key_stdin=1; shift ;;
      *) die "unknown option: $1" ;;
    esac
  done
  case $mode in "" | folders | everywhere) ;; *) die "--mode must be folders or everywhere" ;; esac
  case $here in "" | yes | no) ;; *) die "--here must be yes or no" ;; esac

  check_claude

  # Gather every answer before changing anything.
  local cfg="" key_set=0 endpoint_set=0 saved_endpoint=""
  cfg=$(claude plugin configure "$PLUGIN_ID" --json </dev/null 2>/dev/null) || cfg=""
  option_set "$cfg" key && key_set=1
  option_set "$cfg" endpoint && endpoint_set=1
  if ((endpoint_set)) && [[ $cfg =~ \"endpoint\"[[:space:]]*:[[:space:]]*\"([^\"]*)\" ]]; then
    saved_endpoint=${BASH_REMATCH[1]}
  fi

  if ((key_stdin)); then key=$(cat); fi
  key=$(trim "$key")
  endpoint=$(trim "$endpoint")
  if [[ -z $key ]] && have_tty; then
    if ((key_set)); then
      printf 'Bonfires key (Enter to keep the one already saved): ' >/dev/tty
    else
      printf 'Bonfires key (hidden): ' >/dev/tty
    fi
    IFS= read -rs key </dev/tty || true
    printf '\n' >/dev/tty
    key=$(trim "$key")
  fi
  if [[ -z $key ]] && ((!key_set)); then
    die "no key given: use the hidden prompt in a terminal, or --key-stdin / BONFIRES_KEY. Nothing was changed."
  fi
  if [[ -z $endpoint ]] && have_tty && ((!endpoint_set)); then
    endpoint=$(trim "$(ask "Bonfires endpoint (ends in /agent-bridge/mcp/):")")
  fi
  if [[ -z $endpoint ]] && ((!endpoint_set)); then
    die "no endpoint given: pass --endpoint or BONFIRES_ENDPOINT. Nothing was changed."
  fi
  [[ $key =~ [[:cntrl:]] ]] && die "the key has a control character in it; nothing was changed."
  [[ $endpoint =~ [[:cntrl:]] ]] && die "the endpoint has a control character in it; nothing was changed."
  [[ -n $endpoint && $endpoint == "$saved_endpoint" ]] && endpoint=""

  if [[ -z $mode ]]; then
    mode=folders
    if have_tty; then
      printf 'Where should Bonfires be on?\n  1) Only folders I choose (default)\n  2) Everywhere\n' >/dev/tty
      printf '"On" means every prompt you type in that folder goes to your group'"'"'s memory.\n' >/dev/tty
      case $(trim "$(ask "[1/2]:")") in 2) mode=everywhere ;; esac
    fi
  fi
  if [[ $mode == folders && -z $here ]]; then
    here=no
    if have_tty; then
      resolve_folder
      case $(trim "$(ask "Turn it on in this folder ($FOLDER)? [y/N]")") in [yY] | [yY][eE][sS]) here=yes ;; esac
    fi
  fi
  if [[ $mode == folders && $here == yes ]]; then
    resolve_folder
    refuse_if_committed
  fi

  # Only the values actually given are sent (a partial object is how a key is rotated).
  local payload="" sep=""
  if [[ -n $key ]]; then
    payload=$(printf '"key": "%s"' "$(json_escape "$key")")
    sep=", "
  fi
  if [[ -n $endpoint ]]; then
    payload+=$(printf '%s"endpoint": "%s"' "$sep" "$(json_escape "$endpoint")")
  fi

  # Install once, and bring an existing install up to what the marketplace now holds (a 0.1.x one included).
  local entry out
  entry=$(marketplace_entry)
  if [[ -z $entry ]]; then
    claude plugin marketplace add "$marketplace" </dev/null >/dev/null || die "could not add the marketplace $marketplace"
  else
    if ! same_source "$entry" "$marketplace"; then
      local have
      have=$(json_field "$entry" repo)
      [[ -n $have ]] || have=$(json_field "$entry" path)
      [[ -n $have ]] || have=$(json_field "$entry" url)
      warn "the bonfires marketplace already comes from $have, not $marketplace; keeping it as it is."
    fi
    claude plugin marketplace update bonfires </dev/null >/dev/null 2>&1 \
      || die "could not update the bonfires marketplace (claude plugin marketplace update bonfires); check the network and run this again."
  fi
  if ! out=$(claude plugin install "$PLUGIN_ID" --scope user --json </dev/null 2>&1); then
    [[ $out == *already_installed* || $out == *already_in_goal_state* ]] || die "could not install $PLUGIN_ID at user scope"
  fi
  claude plugin update "$PLUGIN_ID" --scope user --json </dev/null >/dev/null 2>&1 \
    || die "could not update $PLUGIN_ID (claude plugin update $PLUGIN_ID --scope user); run this again."
  if [[ -n $payload ]]; then
    printf '{%s}' "$payload" | claude plugin configure "$PLUGIN_ID" --values-stdin >/dev/null || die "could not save the key"
  fi

  if [[ $mode == folders ]]; then
    user_scope disable # install enabled it at user scope
    printf 'Bonfires is off everywhere except the folders you choose %s.\n' "$RUNNING"
    if [[ $here == yes ]]; then turn_on_here; fi
  else
    user_scope enable
    printf 'Bonfires is on in every folder.\n'
  fi
  if [[ -n $payload ]]; then printf 'Saved.\n'; else printf 'Key and endpoint kept as they were.\n'; fi
  print_later
}

main() {
  local cmd=setup
  if (($#)); then
    case $1 in setup | on | off | everywhere | folders) cmd=$1; shift ;; esac
  fi
  case $cmd in
    setup) setup "$@" ;;
    on) check_claude; turn_on_here ;;
    off) check_claude; turn_off_here ;;
    everywhere) check_claude; user_scope enable; printf 'Bonfires is on in every folder.\n' ;;
    folders)
      check_claude
      user_scope disable
      printf 'Bonfires is off everywhere except the folders you turn on %s.\n' "$RUNNING"
      printf 'To turn it on in a folder, run this there: %s\n' "$(on_cmd)"
      ;;
  esac
}

main "$@"
