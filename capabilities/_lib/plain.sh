#!/usr/bin/env bash
armature_plain() {
  [ ! -L "$1/.armature" ] && { [ ! -e "$1/.armature" ] || [ -d "$1/.armature" ]; } && [ ! -L "$2" ] && { [ ! -e "$2" ] || [ -f "$2" ]; }
}
