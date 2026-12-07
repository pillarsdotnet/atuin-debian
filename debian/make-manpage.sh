#!/bin/bash
# Build a manual page for a clap-based dispatcher from the binary itself.
#
# Generic on purpose: several packages in this estate ship a subcommand-driven
# binary with no manual page, and each needed the same thing. "<tool> --help"
# lists subcommand summaries and documents none of their options; the real
# documentation is in "<tool> help <command>", so this asks the binary for each
# one.
#
# THIS FILE IS SHARED BYTE FOR BYTE between atuin-debian and zellij-debian, so
# a fix to either belongs in both - "cmp" says whether they are still in step.
# The copies in ruff, uv, jujutsu, forgejo-runner, lazyjira and rumdl predate
# it and have each diverged; this is the newest and the one to copy from. The
# header is written so that adding a package needs no edit here beyond the two
# names above.
#
# It degrades correctly for a binary with no subcommands at all - uvx is one -
# in which case no COMMANDS section is produced and the page is simply the
# top-level help.
#
# SCOPE, STATED HONESTLY: the FIRST level only. Several of these subcommands
# have their own - "uv pip install", "uv tool run", "zellij action" - and
# recursing into all of them would multiply an already large page for
# diminishing return. The COMMANDS section says so and points the reader at
# "<tool> help <command> <subcommand>".
#
# Usage: make-manpage.sh <binary> <version> <output.1> <one-line description>
set -euo pipefail

binary="${1:?usage: $0 <binary> <version> <output> <description>}"
version="${2:?}"
output="${3:?}"
description="${4:?}"
include="$(mktemp)"
trap 'rm -f "$include"' EXIT

# Roff reads a leading "." or "'" as a request and a backslash as an escape,
# and help output contains all three. "\&" is a zero-width character, so
# prefixing every line makes it safe whatever it starts with; the backslash
# doubling must come first or it would eat the prefix.
roff_escape() {
    sed -e 's/\\/\\e/g' -e 's/^/\\\&/'
}

# TWO HELP SHAPES, because clap programs do not all use the same one. Most
# print a single "Commands:" block; atuin groups its 34 subcommands under its
# own headings instead - "AI:", "Sync & account:", "Data:" - with no
# "Commands:" anywhere. Looking only for that block found nothing there and
# produced a page with no COMMANDS section at all, silently, which is the worst
# of the three outcomes.
#
# So: prefer the block when it exists, and otherwise take every line that looks
# like a subcommand entry - exactly two spaces, a lowercase name, then two or
# more spaces before its description. That shape excludes the group headings,
# which sit at column zero, and the "Usage:" line.
commands="$("$binary" --help 2>/dev/null \
    | sed -n '/^Commands:/,/^$/p' \
    | sed -n 's/^  \([a-z][a-z-]*\) .*/\1/p' || true)"
if [ -z "$commands" ]; then
    commands="$("$binary" --help 2>/dev/null \
        | sed -n 's/^  \([a-z][a-z-]*\)  \+.*/\1/p' || true)"
fi

{
    if [ -n "$commands" ]; then
        printf '[COMMANDS]\n'
        printf 'Generated from\n.B %s help <command>\n' "$(basename "$binary")"
        printf 'at package build time, so it matches the installed version.\n'
        printf 'Subcommands of these commands are not reproduced here; see\n'
        printf '.B %s help <command> <subcommand>\\fR.\n' "$(basename "$binary")"
        while read -r command; do
            [ -n "$command" ] || continue
            printf '.SS %s\n' "$command"
            printf '.nf\n'
            "$binary" help "$command" 2>/dev/null | roff_escape
            printf '.fi\n'
        done <<< "$commands"
    fi
} > "$include"

# --no-discard-stderr IS DETECTED, NOT ASSUMED. help2man reads a program's
# --help from STDOUT, and a Go program using the standard "flag" package writes
# its usage to STDERR instead - so help2man fails outright with
#
#   help2man: can't get `--help' info from ./lazyjira
#
# and says to try --no-discard-stderr. Passing it unconditionally would be
# wrong the other way: for a program that writes help to stdout it folds any
# incidental stderr noise into the page. So this tries the clean way first and
# falls back, which keeps one script correct for both.
stderr_flag=""
if ! "$binary" --help >/dev/null 2>&1 \
   || [ -z "$("$binary" --help 2>/dev/null)" ]; then
    stderr_flag="--no-discard-stderr"
fi

# --include ONLY IF THERE IS SOMETHING TO INCLUDE. help2man rejects an empty
# include file outright ("no valid information found"), which is how the first
# run of this against uvx failed: uvx has no subcommands, so the file was
# empty, and passing it turned a page that should have generated fine into a
# build failure.
if [ -s "$include" ]; then
    help2man --no-info $stderr_flag --section=1 \
        --name="$description" \
        --version-string="$version" \
        --include="$include" \
        "$binary" > "$output"
else
    help2man --no-info $stderr_flag --section=1 \
        --name="$description" \
        --version-string="$version" \
        "$binary" > "$output"
fi
