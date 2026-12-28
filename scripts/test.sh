#!/usr/bin/env bash
# Copyright (C) 2026 Execute Software
# SPDX-License-Identifier: MIT
set -euo pipefail
cd "$(dirname "$0")/.."
unset COVENANT_CLI COVENANT_MANAGER
scripts/prepare.sh
tests/pack.sh
tests/transactions.sh
tests/self-update.sh
