#!/usr/bin/env bash
# usage: curiosity/run_fault.sh <exp> <fault> [observe_secs=480] [reset=yes]
# Runs one fault deploy per the experiment procedure, keeps the probe running
# through the reset deploy, and saves probe log, run JSON, and ECS events.
set -u
cd "$(dirname "$0")/.."
source curiosity/env.sh
EXP=$1; FAULT=$2; OBS=${3:-480}; RESET=${4:-yes}
P=curiosity/logs/$EXP-$FAULT
log() { echo "[$(date -u +%H:%M:%S)] $*" | tee -a "$P-notes.txt"; }

dispatch() { # $1 fault -> echoes run id
  local since; since=$(date -u +%Y-%m-%dT%H:%M:%SZ)
  "$GH" workflow run "$WF" -R "$REPO" -f fault="$1" >/dev/null
  for _ in $(seq 1 30); do
    id=$("$GH" run list -R "$REPO" -w "$WF" -e workflow_dispatch -L 5 --json databaseId,createdAt \
      -q "[.[] | select(.createdAt >= \"$since\")] | sort_by(.createdAt) | .[0].databaseId // empty")
    [ -n "$id" ] && { echo "$id"; return; }
    sleep 3
  done
}

watch_run() { # $1 run id, $2 label
  if timeout 600 "$GH" run watch "$1" -R "$REPO" --interval 15 >/dev/null 2>&1; then :; else
    if [ "$("$GH" run view "$1" -R "$REPO" --json status -q .status)" != completed ]; then
      log "$2 run $1 HUNG >10 min, cancelling"; "$GH" run cancel "$1" -R "$REPO"; sleep 10
    fi
  fi
  "$GH" run view "$1" -R "$REPO" --json databaseId,url,conclusion,createdAt,updatedAt,jobs > "$P-$2-run.json"
  log "$2 run $1 conclusion=$(jq -r .conclusion "$P-$2-run.json") url=$(jq -r .url "$P-$2-run.json")"
}

stable() { # true when one deployment, COMPLETED
  aws ecs describe-services --cluster "$CLUSTER" --services "$SERVICE" \
    --query 'length(services[0].deployments)==`1` && services[0].deployments[0].rolloutState==`COMPLETED`' --output text | grep -q True
}

START_ISO=$(date +%Y-%m-%dT%H:%M:%S)  # local time, matches CLI createdAt (-07:00)
: > "$P-notes.txt"
log "start exp=$EXP fault=$FAULT td_before=$(aws ecs describe-services --cluster "$CLUSTER" --services "$SERVICE" --query 'services[0].taskDefinition' --output text | sed 's/.*\///') version_before=$(curl -s -m 5 "$BASE/" | jq -r .version)"
curiosity/probe.sh "$P-probe.log" & PROBE=$!
trap 'kill $PROBE 2>/dev/null' EXIT

ID=$(dispatch "$FAULT"); log "fault run dispatched id=$ID"
watch_run "$ID" fault

# Observe ECS after the workflow finishes (the E0 deploy does not wait).
for _ in $(seq 1 $((OBS / 15))); do stable && { log "service stable after fault deploy"; break; }; sleep 15; done
stable || log "service NOT stable ${OBS}s after fault run finished"
log "after fault: td=$(aws ecs describe-services --cluster "$CLUSTER" --services "$SERVICE" --query 'services[0].taskDefinition' --output text | sed 's/.*\///') version=$(curl -s -m 5 "$BASE/" | jq -r .version) menu=$(curl -s -m 5 -o /dev/null -w '%{http_code}' "$BASE/api/order/menu")"

if [ "$RESET" = yes ]; then
  RID=$(dispatch none); log "reset run dispatched id=$RID"
  watch_run "$RID" reset
  RTD=$(aws ecs describe-services --cluster "$CLUSTER" --services "$SERVICE" --query 'services[0].taskDefinition' --output text)
  RVER=$(aws ecs describe-task-definition --task-definition "$RTD" --query 'taskDefinition.containerDefinitions[0].image' --output text | sed 's/.*://')
  for _ in $(seq 1 40); do stable && break; sleep 15; done
  for _ in $(seq 1 40); do v=$(curl -s -m 5 "$BASE/" | jq -r .version); [ "$v" = "$RVER" ] && break; sleep 5; done
  log "reset: expected_version=$RVER live_version=$v stable=$(stable && echo yes || echo no)"
fi

sleep 10; kill $PROBE 2>/dev/null
{
  echo "# ECS service events since $START_ISO local (-07:00)"
  aws ecs describe-services --cluster "$CLUSTER" --services "$SERVICE" \
    --query "reverse(services[0].events[?createdAt>='$START_ISO'].[createdAt,message])" --output text
  echo; echo "# deployments"
  aws ecs describe-services --cluster "$CLUSTER" --services "$SERVICE" --query 'services[0].deployments'
  echo; echo "# recently stopped tasks"
  T=$(aws ecs list-tasks --cluster "$CLUSTER" --service-name "$SERVICE" --desired-status STOPPED --query taskArns --output text)
  [ -n "$T" ] && aws ecs describe-tasks --cluster "$CLUSTER" --tasks $T \
    --query 'tasks[].[taskDefinitionArn,createdAt,stoppedAt,stopCode,stoppedReason,containers[0].exitCode]' --output text
} > "$P-ecs-events.txt"
log "analysis:"; curiosity/analyze.sh "$P-probe.log" | tee -a "$P-notes.txt"
log "done"
