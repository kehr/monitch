#!/bin/bash
set -euo pipefail
if command git ls-files | command grep -E '(^|/)(\.build|build|dist|DerivedData|__pycache__)/|\.pyc$'; then
    command printf 'Tracked build or cache artifacts are forbidden.\n' >&2
    exit 1
fi
