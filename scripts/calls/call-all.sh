#!/usr/bin/env bash
ssh -t world01 "cd /opt/spooftest && ./spoof_test.py $*"
read -r -p "next > " _
echo
echo "Doing scenario 8: the real IT Help Desk calling Josh's desk, 519-940-1100, from inside Machport on pbx01."
echo "It should ring as MACHPORT HELP DESK 519-940-1000, and sbc01 never sees it."
echo "Calling..."
"$(dirname "$0")/call-08-helpdesk-internal.sh"
echo "Done. Check the phone."
