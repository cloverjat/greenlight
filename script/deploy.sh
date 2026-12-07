#!/usr/bin/env bash
# Usage: PLATFORM=0x.. CHECKER=0x.. ./script/deploy.sh
# Uses an encrypted Foundry keystore: cast wallet import greenlight-test --interactive
set -euo pipefail
forge create src/Greenlight.sol:Greenlight --broadcast --legacy \
  --rpc-url https://rpc-test.qday.info --account greenlight-test \
  --constructor-args 0x456569838f1d43009A91ebA4263147Afd7233483 "$PLATFORM" "$CHECKER" "${SCREENING_FEE:-1000000}"
