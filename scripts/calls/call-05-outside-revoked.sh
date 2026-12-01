#!/usr/bin/env bash
ssh -t world01 "cd /opt/spooftest && ./spoof_test.py 5 $*"
