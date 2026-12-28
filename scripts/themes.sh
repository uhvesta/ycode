#!/bin/sh
# Writes code/themes/ into code/bundled.blood, since Blood can't take in a file when it compiles. Run it
# after changing a theme; a test says when somebody forgot.
set -e
cd "$(dirname "$0")/../code"
{
    printf '/// Written by scripts/themes.sh from the files in code/themes.\nnamespace ycode\n\n'
    printf '/// The themes that come with ycode, by name: each a name and the text of its `.xccolortheme`.\n'
    printf 'pub const BUNDLED_THEMES: [(str, str); %s] = [\n' "$(find themes -name '*.xccolortheme' | wc -l | tr -d ' ')"
    LC_ALL=C
    for f in themes/*.xccolortheme; do
        printf '    ("%s", r#"' "$(basename "$f" .xccolortheme)"
        cat "$f"
        printf '"#),\n'
    done
    printf ']\n'
} > bundled.blood
