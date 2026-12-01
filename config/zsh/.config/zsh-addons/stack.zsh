#!/usr/bin/env zsh

function gtt {
  case "${1:-}" in
    init)
      shift
      gh stack init "$@"
      ;;
  esac
}
