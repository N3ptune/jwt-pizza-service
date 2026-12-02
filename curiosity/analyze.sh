#!/usr/bin/env bash
# usage: curiosity/analyze.sh <probe log>
L=$1
echo "samples=$(wc -l < "$L") span=$(head -1 "$L" | cut -d' ' -f2)..$(tail -1 "$L" | cut -d' ' -f2)"
awk 'NR>1{d=$1-pt; if(pb) e+=d; if(pr) er+=d; if(pm) em+=d}
     {pt=$1; pr=($3!=200); pm=($4!=200); pb=(pr||pm)}
     END{printf "error_s=%d root_err_s=%d menu_err_s=%d\n", e, er, em}' "$L"
awk '($3!=200||$4!=200){if(!f)f=$2; l=$2; n++} END{print "first_err="f, "last_err="l, "err_samples="n+0}' "$L"
echo "status pairs:"; awk '{print "  "$3, $4}' "$L" | sort | uniq -c
echo "version transitions:"; awk '$5!=v{print "  "$2, $5; v=$5}' "$L"
