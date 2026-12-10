#!/bin/zsh
set -euo pipefail

python3 -B "${0:A:h}/test_performance_monitor.py"
