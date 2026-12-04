#!/usr/bin/env bash
# Wait for the Claude bot's answer to one `@claude` request on a PR.
#
#   bash wait-for-bot.sh <owner> <repo> <pr> <request_comment_id> [max_seconds=540]
#
# Read-only: it only reads comments, reactions and workflow runs through `gh`.
# Prints one line and exits with:
#   done <comment_id> <html_url>  0    the bot's finished answer to this request
#   no-trigger                    3    90 s after the request: no bot 👀 on it, no bot comment
#   run-ended <run_url>           4    the bot's run completed, 60 s later still no finished answer
#   timeout                       124  max_seconds after the request
#   (error on stderr)             2    bad arguments, wrong PR, or gh failing repeatedly
# Every window counts from the request's created_at, so an old request answers at once.

set -u -o pipefail

usage() { echo "usage: bash wait-for-bot.sh <owner> <repo> <pr> <request_comment_id> [max_seconds=540]" >&2; exit 2; }
fail() { echo "wait-for-bot: $*" >&2; exit 2; }

[ $# -ge 4 ] && [ $# -le 5 ] || usage
OWNER=$1 REPO=$2 PR=$3 REQ=$4 MAX=${5:-540}

# Every value below ends up inside a jq filter or a URL: validate before use.
printf '%s' "$OWNER" | grep -Eq '^[A-Za-z0-9][A-Za-z0-9-]*$' || fail "bad owner: $OWNER"
printf '%s' "$REPO" | grep -Eq '^[A-Za-z0-9._-]+$' || fail "bad repo: $REPO"
printf '%s' "$PR" | grep -Eq '^[0-9]+$' || fail "bad pr: $PR"
printf '%s' "$REQ" | grep -Eq '^[0-9]+$' || fail "bad request comment id: $REQ"
printf '%s' "$MAX" | grep -Eq '^[0-9]+$' || fail "bad max_seconds: $MAX"

BOT='claude[bot]'
POLL=10
NO_TRIGGER_AFTER=90
RUN_GRACE=60

epoch() { # ISO-8601 UTC (YYYY-MM-DDTHH:MM:SSZ) -> seconds; GNU date, then BSD date
  date -u -d "$1" +%s 2>/dev/null || date -u -j -f '%Y-%m-%dT%H:%M:%SZ' "$1" +%s 2>/dev/null
}

# 1. The request: author, created_at, and that it belongs to this PR.
REQ_INFO=$(gh api "repos/$OWNER/$REPO/issues/comments/$REQ" \
  --jq '[.user.login, .created_at, .issue_url] | @tsv' | tr -d '\r') || fail "cannot read comment $REQ"
REQUESTER=$(printf '%s' "$REQ_INFO" | cut -f1)
CREATED=$(printf '%s' "$REQ_INFO" | cut -f2)
ISSUE_URL=$(printf '%s' "$REQ_INFO" | cut -f3)
printf '%s' "$REQUESTER" | grep -Eq '^[A-Za-z0-9][A-Za-z0-9-]*(\[bot\])?$' || fail "unexpected author login: $REQUESTER"
printf '%s' "$CREATED" | grep -Eq '^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z$' || fail "unexpected created_at: $CREATED"
case "$ISSUE_URL" in
  */repos/"$OWNER"/"$REPO"/issues/"$PR") ;;
  *) fail "comment $REQ is not on $OWNER/$REPO#$PR" ;;
esac
START=$(epoch "$CREATED") || fail "cannot parse $CREATED with date"
[ -n "$START" ] || fail "cannot parse $CREATED with date"

# Bot comments created after the request, one per line:
#   id <TAB> finished(1|0) <TAB> run_url <TAB> html_url
LIST_FILTER=".[] | select(.user.login == \"$BOT\" and .user.type == \"Bot\" and .created_at > \"$CREATED\")
  | [(.id | tostring),
     (if (.body // \"\" | startswith(\"**Claude finished @$REQUESTER's task\")) then \"1\" else \"0\" end),
     (([(.body // \"\") | match(\"https://github\\\\.com/[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+/actions/runs/[0-9]+\")][0].string) // \"-\"),
     .html_url] | @tsv"
EYES_FILTER="[.[] | select(.user.login == \"$BOT\")] | length"

errors=0
run_done_at=""
while :; do
  NOW=$(date -u +%s)
  ELAPSED=$((NOW - START))

  if ROWS=$(gh api "repos/$OWNER/$REPO/issues/$PR/comments?since=$CREATED&per_page=100" --paginate --jq "$LIST_FILTER" 2>/dev/null | tr -d '\r'); then
    errors=0
    FINISHED=$(printf '%s\n' "$ROWS" | awk -F '\t' '$2 == "1" { print $1 " " $4; exit }')
    if [ -n "$FINISHED" ]; then
      echo "done $FINISHED"
      exit 0
    fi
    # The bot's working comment for this request: the earliest unfinished one.
    WORKING=$(printf '%s\n' "$ROWS" | awk -F '\t' '$2 == "0" { print $3; exit }')
    if [ -n "$WORKING" ] && [ "$WORKING" != "-" ]; then
      RUN_ID=${WORKING##*/}
      STATUS=$(gh run view "$RUN_ID" -R "$OWNER/$REPO" --json status --jq .status 2>/dev/null || true)
      if [ "$STATUS" = "completed" ]; then
        [ -n "$run_done_at" ] || run_done_at=$NOW
        if [ $((NOW - run_done_at)) -ge "$RUN_GRACE" ]; then
          echo "run-ended $WORKING"
          exit 4
        fi
      fi
    fi
    if [ -z "$ROWS" ] && [ "$ELAPSED" -ge "$NO_TRIGGER_AFTER" ]; then
      EYES=$(gh api "repos/$OWNER/$REPO/issues/comments/$REQ/reactions?content=eyes&per_page=100" --jq "$EYES_FILTER" 2>/dev/null | tr -d '\r')
      if [ "$EYES" = "0" ]; then # an API error leaves it empty: keep waiting
        echo "no-trigger"
        exit 3
      fi
    fi
  else
    errors=$((errors + 1))
    [ "$errors" -lt 5 ] || fail "gh failed 5 times in a row listing comments of $OWNER/$REPO#$PR"
  fi

  if [ "$ELAPSED" -ge "$MAX" ]; then
    echo "timeout"
    exit 124
  fi
  sleep "$POLL"
done
