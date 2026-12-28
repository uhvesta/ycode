#!/bin/sh
# Writes the files that the packages carry into Blood, which can't take in a file when it compiles: the
# themes and the languages table into code/bundled.blood, the queries into syntax/bundled.blood. Run it
# after changing one; tests say when somebody forgot.
set -e
cd "$(dirname "$0")/.."
LC_ALL=C
export LC_ALL

# FOLDER SUFFIX NAME: a list of the files there, each its name and its text.
list() {
    printf 'pub const %s: [(str, str); %s] = [\n' "$3" "$(find "$1" -name "*.$2" | wc -l | tr -d ' ')"
    for f in "$1"/*."$2"; do
        printf '    ("%s", r##"' "$(basename "$f" ".$2")"
        cat "$f"
        printf '"##),\n'
    done
    printf ']\n'
}

{
    printf '/// Written by scripts/bundle.sh from the files in code/.\nnamespace ycode\n\n'
    printf '/// The languages table, `languages.json`.\npub const LANGUAGES: str = r##"'
    cat code/languages.json
    printf '"##\n\n/// The themes that come with ycode, by name: each a name and the text of its `.xccolortheme`.\n'
    list code/themes xccolortheme BUNDLED_THEMES
} > code/bundled.blood
{
    printf '/// Written by scripts/bundle.sh from the files in syntax/queries.\nnamespace ycode.syntax\n\n'
    printf '/// What to colour and list in each language, by the name of its query.\n'
    list syntax/queries scm QUERIES
} > syntax/bundled.blood
