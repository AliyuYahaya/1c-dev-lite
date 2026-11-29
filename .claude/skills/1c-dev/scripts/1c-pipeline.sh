#!/usr/bin/env bash
# 1c-dev (lite) · © 2026 AliyuYahaya · github.com/AliyuYahaya/1c-dev-lite
# 1c-pipeline.sh: one call that checks, loads, updates and proves a 1C configuration extension (macOS/Linux).
# Runs the steps in order, stops at the first failure and prints a short summary. Run it, do not source it.
#
#   bash 1c-pipeline.sh --ib <infobase folder> --ext <extension dump> --name <Extension> [options]
#
# Steps (each can be left out with --skip <step>[,<step>...]):
#   extcheck      python3 extcheck.py <ext> --main <main dump>     stops on errors
#   backup        copy the infobase folder (only with --backup <dir>)
#   baseline      save main /CheckConfig logs before the load (only with --save-baseline and --baseline <dir>)
#   load          /LoadConfigFromFiles <ext> -Extension <Name>
#   update        /UpdateDBCfg -Extension <Name>
#   checkmodules  /CheckModules -ThinClient -WebClient -Server -Extension <Name>   expects "No syntax errors found!"
#   checkconfig   /CheckConfig for the extension (expects "No errors found"), then for the main configuration in
#                 two runs compared with the baseline logs (only with --baseline <dir>): only NEW lines fail
#   verify        build an .epf from XML, run it in the thin client, judge by its log (only with --verify)
#
# Options:
#   --ib DIR              file infobase folder (required)
#   --ext DIR             extension XML dump (required for extcheck and load)
#   --name NAME           extension name (required); must match <Name> in <ext>/Configuration.xml
#   --main DIR            main configuration dump, passed to extcheck as --main
#   --user U              infobase user (leave out for a base without users: then /N is not passed)
#   --password P          password (leave out when empty: /P "" breaks authentication)
#   --platform DIR        platform folder (default /opt/1cv8/8.3.27.1859, or $ONEC_PLATFORM)
#   --training            training platform (1cv8t / 1cv8ct), newest /opt/1cv8t/<version> unless --platform
#   --logs DIR            log folder (default ./1c-pipeline-logs/<timestamp>)
#   --skip LIST           steps to leave out, comma-separated (cc-main leaves out only the main configuration check)
#   --backup DIR          copy the infobase to DIR/<timestamp> before the load; a failed copy stops the pipeline
#   --baseline DIR        folder with the main /CheckConfig baseline logs main-client.log and main-refs.log
#   --save-baseline       run both main /CheckConfig halves before the load and save them into --baseline DIR
#   --cc-ext-flags "..."  /CheckConfig flags for the extension (default "-ThinClient -WebClient -Server")
#   --verify XML          root XML of a runner data processor; repeat for several runners (run in order)
#   --verify-log FILE     the log that runner writes; give one per --verify, in the same order
#   --verify-ok RE        extended regex the last log line must match (default "^(DONE|OK|PASS)")
#   --verify-fail RE      a log line matching it fails the run (default "^(ERROR|FAIL)")
#   --time-limit SEC      kill a 1C process that runs longer and report it as hung (default 600)
#   --intercepts          the extension intercepts vendor code: print the safe-mode reminder
#   --extcheck FILE       extcheck.py to use (default: found next to this script or in the repo skills)
#   --python CMD          Python to run extcheck with (default python3, then python)
#   --no-name-check       do not compare --name with the dump's Configuration.xml
#
# Exit code 0 = PIPELINE OK, 1 = PIPELINE FAILED (the summary names the step and prints its log).

# Started with zsh: behave like sh (word splitting of the flag lists).
[ -n "${ZSH_VERSION:-}" ] && emulate sh
HERE=$(cd "$(dirname "$0")" && pwd)
IB=''; EXT=''; NAME=''; MAIN=''; USER_1C=''; PW_1C=''; PLATFORM="${ONEC_PLATFORM:-}"; TRAINING=0
LOGS=''; SKIP=','; BACKUP=''; BASELINE=''; SAVE_BASELINE=0; CC_EXT_FLAGS='-ThinClient -WebClient -Server'
VERIFY_XML=(); VERIFY_LOG=(); VERIFY_OK='^(DONE|OK|PASS)'; VERIFY_FAIL='^(ERROR|FAIL)'
LIMIT=600; INTERCEPTS=0; EXTCHECK=''; PY=''; NAME_CHECK=1

die_usage() { echo "ERROR: $1"; echo "Usage: bash $0 --ib <infobase> --ext <extension dump> --name <Extension> [options] (see the header)"; exit 1; }
need_val() { [ $# -ge 2 ] && [ -n "$2" ] || die_usage "$1 needs a value"; }

while [ $# -gt 0 ]; do
  case "$1" in
    --ib) need_val "$@"; IB="$2"; shift 2 ;;
    --ext) need_val "$@"; EXT="$2"; shift 2 ;;
    --name) need_val "$@"; NAME="$2"; shift 2 ;;
    --main) need_val "$@"; MAIN="$2"; shift 2 ;;
    --user) need_val "$@"; USER_1C="$2"; shift 2 ;;
    --password) PW_1C="${2:-}"; shift 2 ;;
    --platform) need_val "$@"; PLATFORM="$2"; shift 2 ;;
    --training) TRAINING=1; shift ;;
    --logs) need_val "$@"; LOGS="$2"; shift 2 ;;
    --skip) need_val "$@"; SKIP="$SKIP$2,"; shift 2 ;;
    --backup) need_val "$@"; BACKUP="$2"; shift 2 ;;
    --baseline) need_val "$@"; BASELINE="$2"; shift 2 ;;
    --save-baseline) SAVE_BASELINE=1; shift ;;
    --cc-ext-flags) need_val "$@"; CC_EXT_FLAGS="$2"; shift 2 ;;
    --verify) need_val "$@"; VERIFY_XML+=("$2"); shift 2 ;;
    --verify-log) need_val "$@"; VERIFY_LOG+=("$2"); shift 2 ;;
    --verify-ok) need_val "$@"; VERIFY_OK="$2"; shift 2 ;;
    --verify-fail) need_val "$@"; VERIFY_FAIL="$2"; shift 2 ;;
    --time-limit) need_val "$@"; LIMIT="$2"; shift 2 ;;
    --intercepts) INTERCEPTS=1; shift ;;
    --extcheck) need_val "$@"; EXTCHECK="$2"; shift 2 ;;
    --python) need_val "$@"; PY="$2"; shift 2 ;;
    --no-name-check) NAME_CHECK=0; shift ;;
    -h|--help) sed -n '2,45p' "$0"; exit 0 ;;
    *) die_usage "unknown option: $1" ;;
  esac
done

[ -n "$IB" ] || die_usage "--ib is required"
[ -n "$NAME" ] || die_usage "--name is required"
case "$LIMIT" in ''|*[!0-9]*) die_usage "--time-limit must be a number of seconds" ;; esac
SKIP=$(printf '%s' "$SKIP" | tr -d ' ')
skipped() { case "$SKIP" in *",$1,"*) return 0 ;; *) return 1 ;; esac; }
for s in $(printf '%s' "$SKIP" | tr ',' ' '); do
  case "$s" in extcheck|backup|baseline|load|update|checkmodules|checkconfig|cc-main|verify) ;; *) die_usage "--skip: unknown step '$s'" ;; esac
done

# Platform: full by default, training with --training; a folder holding only training executables means training.
newest_training() {
  v=$(ls -1 /opt/1cv8t 2>/dev/null | grep -E '^[0-9]+(\.[0-9]+)+$' | sort -t. -k1,1n -k2,2n -k3,3n -k4,4n | tail -n 1)
  if [ -n "$v" ]; then echo "/opt/1cv8t/$v"; else echo "/opt/1cv8t/8.3.27.1859"; fi
}
if [ -z "$PLATFORM" ]; then
  if [ "$TRAINING" = 1 ]; then PLATFORM=$(newest_training)
  else PLATFORM=/opt/1cv8/8.3.27.1859
    # Linux installs the platform under /opt/1cv8/x86_64/<version>.
    [ ! -e "$PLATFORM/1cv8" ] && [ -x /opt/1cv8/x86_64/8.3.27.1859/1cv8 ] && PLATFORM=/opt/1cv8/x86_64/8.3.27.1859
  fi
fi
[ ! -x "$PLATFORM/1cv8" ] && [ -x "$PLATFORM/1cv8t" ] && TRAINING=1
if [ "$TRAINING" = 1 ]; then DESIGNER="$PLATFORM/1cv8t"; CLIENT="$PLATFORM/1cv8ct"
else DESIGNER="$PLATFORM/1cv8"; CLIENT="$PLATFORM/1cv8c"; fi

LOGIN=()
[ -n "$USER_1C" ] && LOGIN+=(/N "$USER_1C")
[ -n "$PW_1C" ] && LOGIN+=(/P "$PW_1C")
[ -n "$LOGS" ] || LOGS="$PWD/1c-pipeline-logs/$(date +%Y%m%d-%H%M%S)"
mkdir -p "$LOGS" || { echo "ERROR: cannot create the log folder $LOGS"; exit 1; }
LOGS=$(cd "$LOGS" && pwd)
SUMMARY="$LOGS/summary.txt"; : > "$SUMMARY"
T0=$(date +%s); N=0; WD=''

cleanup() { [ -n "$WD" ] && kill "$WD" 2>/dev/null; rm -f "$LOGS/.pid" "$LOGS/.hung"; }
trap cleanup EXIT
trap 'echo "Interrupted."; exit 1' INT TERM

# Log text without BOM and CR, so 1C logs read the same on every platform.
clean() { LC_ALL=C sed -e $'s/\xef\xbb\xbf//g' -e $'s/\r$//' "$1" 2>/dev/null; }
first_line() {
  if [ ! -f "$1" ]; then echo "(no log written)"; return; fi
  l=$(clean "$1" | grep -m1 '[^[:space:]]' | sed 's/^[[:space:]]*//')
  if [ -n "$l" ]; then printf '%s\n' "$l" | cut -c1-110; else echo "(empty log)"; fi
}
last_line() { clean "$1" | grep '[^[:space:]]' | tail -n 1 | sed 's/^[[:space:]]*//' | cut -c1-110; }
# newlog <step>: sets L to the next numbered log file of the step.
newlog() { N=$((N + 1)); L=$(printf '%s/%02d-%s.log' "$LOGS" "$N" "$1"); }

# One summary row: step | rc | seconds | OK/FAIL | first relevant log line.
row() { printf '%-22s | %4s | %5s | %-4s | %s\n' "$1" "$2" "$3" "$4" "$5" >> "$SUMMARY"; }

finish() {
  echo
  echo "== 1c-pipeline summary ($NAME, $(( $(date +%s) - T0 )) s, logs: $LOGS)"
  printf '%-22s | %4s | %5s | %-4s | %s\n' step rc sec res 'first relevant log line'
  cat "$SUMMARY"
  [ "$INTERCEPTS" = 1 ] && safe_mode_note
  if [ -n "$1" ]; then
    if [ -n "$2" ] && [ -f "$2" ] && ! clean "$2" | grep -q '[^[:space:]]'; then
      echo "-- log of $1 is empty: $2"
    elif [ -n "$2" ] && [ -f "$2" ]; then
      echo "-- log of $1: $2 (first 40 lines)"
      clean "$2" | head -n 40
      t=$(clean "$2" | wc -l | tr -d ' '); [ "$t" -gt 40 ] && echo "-- $((t - 40)) more line(s) in $2"
    fi
    echo "PIPELINE FAILED at $1"
    echo "PIPELINE FAILED at $1" >> "$SUMMARY"
    exit 1
  fi
  echo "PIPELINE OK"
  echo "PIPELINE OK" >> "$SUMMARY"
  exit 0
}

safe_mode_note() {
  echo "REMINDER safe mode: $NAME intercepts vendor code. A new extension starts with SafeMode = Yes and then its"
  echo "  &Before/&After/&Around are skipped without an error. Turn safe mode off once (a SafeModeOff runner .epf, or"
  echo "  Designer: Configuration extensions, untick Safe mode); it stays off across later loads."
}

# Run a command in the foreground with a watchdog that kills it after $LIMIT seconds.
# Sets G_RC, G_SEC and G_HUNG (1 = killed by the watchdog).
guarded() {
  rm -f "$LOGS/.pid" "$LOGS/.hung"
  _t=$(date +%s)
  (
    i=0
    while [ "$i" -lt "$LIMIT" ]; do sleep 1; i=$((i + 1)); done
    p=$(cat "$LOGS/.pid" 2>/dev/null)
    if [ -n "$p" ] && kill -0 "$p" 2>/dev/null; then
      : > "$LOGS/.hung"; kill -TERM "$p" 2>/dev/null; sleep 5; kill -KILL "$p" 2>/dev/null
    fi
  ) &
  WD=$!
  # exec keeps the PID, so the watchdog kills exactly this 1C process and nothing else.
  sh -c 'echo $$ > "$0"; exec "$@"' "$LOGS/.pid" "$@"
  G_RC=$?
  kill "$WD" 2>/dev/null; wait "$WD" 2>/dev/null; WD=''
  G_SEC=$(( $(date +%s) - _t ))
  G_HUNG=0; [ -f "$LOGS/.hung" ] && G_HUNG=1
  rm -f "$LOGS/.pid" "$LOGS/.hung"
}

# designer <step> <log> <designer args...>: run Designer in batch mode with the login and /Out <log>.
designer() {
  _s="$1"; _l="$2"; shift 2
  rm -f "$_l"
  echo "-- $_s ..."
  guarded "$DESIGNER" DESIGNER /F "$IB" ${LOGIN[@]+"${LOGIN[@]}"} "$@" /Out "$_l" /DisableStartupDialogs
}

hung_fail() {
  row "$1" "$G_RC" "$G_SEC" FAIL "HUNG: killed after $LIMIT s (--time-limit); rerun the step once"
  finish "$1" "$2"
}

# Lines of <new> that are not in <base>, both normalised (no BOM/CR/blank lines, sorted; duplicates counted).
new_lines() {
  clean "$1" | grep '[^[:space:]]' | sed 's/[[:space:]]*$//' | LC_ALL=C sort > "$LOGS/.a"
  clean "$2" | grep '[^[:space:]]' | sed 's/[[:space:]]*$//' | LC_ALL=C sort > "$LOGS/.b"
  LC_ALL=C comm -13 "$LOGS/.a" "$LOGS/.b"
  rm -f "$LOGS/.a" "$LOGS/.b"
}
count_lines() { clean "$1" | grep -c '[^[:space:]]'; }

echo "1c-pipeline: extension $NAME   infobase $IB"
echo "  platform $PLATFORM$([ "$TRAINING" = 1 ] && echo ' (training)')   user ${USER_1C:-(none)}   time limit $LIMIT s   logs $LOGS"
[ "$INTERCEPTS" = 1 ] && safe_mode_note

# preflight: everything the steps need, checked before any 1C process starts.
pre=''
[ -d "$IB" ] || pre="infobase folder not found: $IB"
[ -z "$pre" ] && [ ! -f "$IB/1Cv8.1CD" ] && pre="no 1Cv8.1CD in $IB (is it a file infobase folder?)"
[ -z "$pre" ] && [ ! -x "$DESIGNER" ] && pre="platform executable not found: $DESIGNER (use --platform or --training)"
if [ -z "$pre" ] && { ! skipped extcheck || ! skipped load; }; then
  if [ -z "$EXT" ]; then pre="--ext <extension dump> is required for extcheck and load"
  elif [ ! -f "$EXT/Configuration.xml" ]; then pre="no Configuration.xml in $EXT (is it an extension dump folder?)"
  elif [ "$NAME_CHECK" = 1 ]; then
    dn=$(clean "$EXT/Configuration.xml" | grep -o -m1 '<Name>[^<]*</Name>' | sed 's/<[^>]*>//g')
    [ "$dn" != "$NAME" ] && pre="--name $NAME does not match <Name>$dn</Name> in $EXT/Configuration.xml (--no-name-check to force)"
    clean "$EXT/Configuration.xml" | grep -q '<ObjectBelonging>Adopted</ObjectBelonging>' ||
      pre="$EXT/Configuration.xml has no <ObjectBelonging>Adopted</ObjectBelonging>: this is a main configuration dump, not an extension"
  fi
fi
if [ -z "$pre" ] && [ ${#VERIFY_XML[@]} -gt 0 ] && ! skipped verify; then
  [ -x "$CLIENT" ] || pre="thin client not found: $CLIENT"
  [ ${#VERIFY_LOG[@]} -eq 0 ] || [ ${#VERIFY_LOG[@]} -eq ${#VERIFY_XML[@]} ] || pre="give one --verify-log per --verify (or none)"
  for x in "${VERIFY_XML[@]}"; do [ -f "$x" ] || pre="verify XML not found: $x"; done
fi
if [ -z "$pre" ] && [ -n "$BASELINE" ] && ! skipped checkconfig && ! skipped cc-main && [ "$SAVE_BASELINE" = 0 ]; then
  [ -f "$BASELINE/main-client.log" ] || [ -f "$BASELINE/main-refs.log" ] ||
    pre="no main-client.log or main-refs.log in $BASELINE: add --save-baseline (before the extension is loaded)"
fi
if [ -z "$pre" ]; then
  # A running 1C session on this base holds the lock: Designer would fail or wait.
  busy=$(ps -A -o pid,command 2>/dev/null | grep '[1]cv8' | grep -F -- "$IB" | grep -v '1c-pipeline' | cut -c1-160)
  [ -n "$busy" ] && pre="1C is running on this infobase, close it first: $busy"
fi
if [ -n "$pre" ]; then row preflight - 0 FAIL "$pre"; finish preflight; fi

# 1. extcheck
if ! skipped extcheck; then
  newlog extcheck; t=$(date +%s)
  if [ -z "$EXTCHECK" ]; then
    [ -f "$HERE/extcheck.py" ] && EXTCHECK="$HERE/extcheck.py"
  fi
  if [ -z "$PY" ]; then
    for c in python3 python; do command -v "$c" > /dev/null 2>&1 && { PY="$c"; break; }; done
  fi
  echo "-- extcheck ..."
  if [ -z "$EXTCHECK" ] || [ ! -f "$EXTCHECK" ]; then
    row extcheck - 0 FAIL "extcheck.py not found: put it next to this script or pass --extcheck (or --skip extcheck)"; finish extcheck
  fi
  [ -n "$PY" ] || { row extcheck - 0 FAIL "no python3/python found (--python CMD, or --skip extcheck)"; finish extcheck; }
  if [ -n "$MAIN" ]; then "$PY" -I "$EXTCHECK" "$EXT" --main "$MAIN" > "$L" 2>&1; rc=$?
  else "$PY" -I "$EXTCHECK" "$EXT" > "$L" 2>&1; rc=$?; fi
  s=$(grep -m1 '^extcheck:' "$L"); [ -n "$s" ] || s=$(first_line "$L")
  [ -z "$MAIN" ] && s="$s (no --main: adopted objects not checked)"
  if [ "$rc" = 0 ]; then row extcheck "$rc" $(( $(date +%s) - t )) OK "$s"
  else row extcheck "$rc" $(( $(date +%s) - t )) FAIL "$s"; finish extcheck "$L"; fi
fi

# 2. backup
if [ -n "$BACKUP" ] && ! skipped backup; then
  newlog backup; t=$(date +%s)
  d="$BACKUP/$(date +%Y%m%d-%H%M%S)"; d0="$d"; i=1
  while [ -e "$d" ]; do i=$((i + 1)); d="$d0-$i"; done
  echo "-- backup ..."
  if { mkdir -p "$d" && cp -R "$IB/." "$d/"; } > "$L" 2>&1; then
    row backup 0 $(( $(date +%s) - t )) OK "$d ($(du -sk "$d" | awk '{ printf "%.1f", $1 / 1024 }') MB)"
  else
    echo "incomplete copy (delete it): $d" >> "$L"
    row backup 1 $(( $(date +%s) - t )) FAIL "backup FAILED, nothing was loaded: $(first_line "$L")"; finish backup "$L"
  fi
fi

# Main configuration /CheckConfig in two halves: all flags at once got the process killed on a big vendor base.
CC_HALVES='client:-ThinClient -WebClient -Server|refs:-ConfigLogIntegrity -IncorrectReferences'

# 3. baseline (optional): main /CheckConfig before the load.
if [ -n "$BASELINE" ] && [ "$SAVE_BASELINE" = 1 ] && ! skipped baseline && ! skipped checkconfig && ! skipped cc-main; then
  mkdir -p "$BASELINE"
  oldifs=$IFS; IFS='|'; set -- $CC_HALVES; IFS=$oldifs
  for h in "$@"; do
    k=${h%%:*}; f=${h#*:}; newlog "baseline-$k"
    # shellcheck disable=SC2086
    designer "baseline-$k" "$L" /CheckConfig $f
    [ "$G_HUNG" = 1 ] && hung_fail "baseline-$k" "$L"
    if [ -f "$L" ] && [ "$(count_lines "$L")" -gt 0 ]; then
      cp "$L" "$BASELINE/main-$k.log"
      row "baseline-$k" "$G_RC" "$G_SEC" OK "saved $(count_lines "$L") line(s) as baseline main-$k.log (rc ignored)"
    else
      row "baseline-$k" "$G_RC" "$G_SEC" FAIL "empty log: the check did not finish, no baseline saved"; finish "baseline-$k" "$L"
    fi
  done
fi

# 4. load
if ! skipped load; then
  newlog load
  designer load "$L" /LoadConfigFromFiles "$EXT" -Extension "$NAME"
  [ "$G_HUNG" = 1 ] && hung_fail load "$L"
  if [ "$G_RC" = 0 ]; then row load 0 "$G_SEC" OK "$(first_line "$L")"
  else row load "$G_RC" "$G_SEC" FAIL "$(first_line "$L") (rc=1 + empty log: a rejected file, load parts with -Files)"; finish load "$L"; fi
fi

# 5. update
if ! skipped update; then
  newlog update
  designer update "$L" /UpdateDBCfg -Extension "$NAME"
  [ "$G_HUNG" = 1 ] && hung_fail update "$L"
  if [ "$G_RC" = 0 ]; then row update 0 "$G_SEC" OK "$(first_line "$L")"
  else row update "$G_RC" "$G_SEC" FAIL "$(first_line "$L")"; finish update "$L"; fi
fi

# 6. checkmodules
if ! skipped checkmodules; then
  newlog checkmodules
  designer checkmodules "$L" /CheckModules -ThinClient -WebClient -Server -Extension "$NAME"
  [ "$G_HUNG" = 1 ] && hung_fail checkmodules "$L"
  if [ "$G_RC" = 0 ] && clean "$L" | grep -q 'No syntax errors found'; then row checkmodules 0 "$G_SEC" OK "$(first_line "$L")"
  else row checkmodules "$G_RC" "$G_SEC" FAIL "$(first_line "$L")"; finish checkmodules "$L"; fi
fi

# 7. checkconfig: the extension, then the main configuration against the baseline. The log decides, not rc.
if ! skipped checkconfig; then
  newlog cc-ext
  # shellcheck disable=SC2086
  designer cc-ext "$L" /CheckConfig $CC_EXT_FLAGS -Extension "$NAME"
  [ "$G_HUNG" = 1 ] && hung_fail cc-ext "$L"
  if clean "$L" | grep -q 'No errors found'; then row cc-ext "$G_RC" "$G_SEC" OK "$(first_line "$L")"
  else row cc-ext "$G_RC" "$G_SEC" FAIL "$(first_line "$L")"; finish cc-ext "$L"; fi

  if [ -n "$BASELINE" ] && ! skipped cc-main; then
    oldifs=$IFS; IFS='|'; set -- $CC_HALVES; IFS=$oldifs
    for h in "$@"; do
      k=${h%%:*}; f=${h#*:}; B="$BASELINE/main-$k.log"
      [ -f "$B" ] || { row "cc-main-$k" - 0 SKIP "no baseline $B"; continue; }
      newlog "cc-main-$k"
      # shellcheck disable=SC2086
      designer "cc-main-$k" "$L" /CheckConfig $f
      [ "$G_HUNG" = 1 ] && hung_fail "cc-main-$k" "$L"
      nb=$(count_lines "$B"); nn=$(count_lines "$L")
      new_lines "$B" "$L" > "$L.new"
      nnew=$(grep -c '[^[:space:]]' "$L.new")
      if [ "$nnew" -gt 0 ]; then
        row "cc-main-$k" "$G_RC" "$G_SEC" FAIL "$nnew NEW line(s) vs baseline: $(head -n 1 "$L.new" | cut -c1-80)"
        finish "cc-main-$k" "$L.new"
      elif [ "$nb" -gt 0 ] && [ "$nn" -lt "$nb" ] && [ "$G_RC" -gt 128 ]; then
        # A killed run leaves a short log that looks like "errors fixed".
        row "cc-main-$k" "$G_RC" "$G_SEC" FAIL "killed (rc=$G_RC) with $nn of $nb baseline lines: not a result, rerun"
        finish "cc-main-$k" "$L"
      else
        row "cc-main-$k" "$G_RC" "$G_SEC" OK "no new lines ($nn line(s), baseline $nb; rc ignored)"
      fi
    done
  fi
fi

# 8. verify: build each runner .epf, run it in the foreground, judge by the last line of its log.
if [ ${#VERIFY_XML[@]} -gt 0 ] && ! skipped verify; then
  vi=0
  for x in "${VERIFY_XML[@]}"; do
    vi=$((vi + 1)); b=$(basename "$x" .xml); vl=''
    [ ${#VERIFY_LOG[@]} -gt 0 ] && vl=$(printf '%s\n' "${VERIFY_LOG[@]}" | sed -n "${vi}p")
    E="$LOGS/$b.epf"; newlog "build-$b"; rm -f "$E"
    designer "build-$b" "$L" /LoadExternalDataProcessorOrReportFromFiles "$x" "$E"
    [ "$G_HUNG" = 1 ] && hung_fail "build-$b" "$L"
    if [ "$G_RC" != 0 ] || [ ! -f "$E" ]; then row "build-$b" "$G_RC" "$G_SEC" FAIL "$(first_line "$L")"; finish "build-$b" "$L"; fi
    bs=$G_SEC
    [ -n "$vl" ] && rm -f "$vl"
    echo "-- verify-$b ... (a modal error window in 1C must be closed with OK)"
    # Foreground on purpose: the runner exits by itself through Exit(False).
    guarded "$CLIENT" ENTERPRISE /F "$IB" ${LOGIN[@]+"${LOGIN[@]}"} /Execute "$E" /DisableStartupMessages /DisableStartupDialogs
    sec=$((bs + G_SEC)); newlog "verify-$b"
    if [ -z "$vl" ]; then
      : > "$L"
      [ "$G_HUNG" = 1 ] && hung_fail "verify-$b" "$L"
      if [ "$G_RC" = 0 ]; then row "verify-$b" 0 "$sec" OK "no --verify-log given: judged by rc only"
      else row "verify-$b" "$G_RC" "$sec" FAIL "rc=$G_RC and no --verify-log to judge by"; finish "verify-$b"; fi
      continue
    fi
    if [ ! -f "$vl" ]; then
      echo "(the runner wrote no log: $vl; a compile error shows as a modal window, see $IB/1Cv8Log/*.lgp)" > "$L"
      row "verify-$b" "$G_RC" "$sec" FAIL "$([ "$G_HUNG" = 1 ] && echo "HUNG after $LIMIT s, ")no log written: $vl"; finish "verify-$b" "$L"
    fi
    cp "$vl" "$L"
    bad=$(clean "$L" | sed 's/^[[:space:]]*//' | grep -E -m1 -- "$VERIFY_FAIL")
    last=$(last_line "$L")
    note=''; [ "$G_RC" != 0 ] && note=" (rc=$G_RC ignored: judged by the log)"
    if [ -n "$bad" ]; then row "verify-$b" "$G_RC" "$sec" FAIL "$(printf '%s' "$bad" | cut -c1-100)"; finish "verify-$b" "$L"
    elif printf '%s\n' "$last" | grep -Eq -- "$VERIFY_OK"; then row "verify-$b" "$G_RC" "$sec" OK "$last$note"
    else
      row "verify-$b" "$G_RC" "$sec" FAIL "$([ "$G_HUNG" = 1 ] && echo "HUNG after $LIMIT s, ")last line is not ok: $last"
      finish "verify-$b" "$L"
    fi
  done
fi

finish ''
