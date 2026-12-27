#!/usr/bin/env bash
# Compatibility entry point for installations predating install.sh.
exec bash "$(dirname -- "$0")/install.sh" "$@"
