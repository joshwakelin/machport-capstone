#!/usr/bin/env bash
TARGET="${1:-15199401100}"
ssh pbx01 "sudo asterisk -rx \"channel originate Local/${TARGET}@helpdesk-out application Wait 10\""
