#!/bin/sh
# Fails if the app's name or bundle ID is written anywhere but in Config/App.xcconfig, or a property list is broken.
set -eu
cd "$(dirname "$0")/.."

# Outside a git checkout the search below finds nothing, which would look like success.
git rev-parse --is-inside-work-tree >/dev/null

setting() { sed -n "s/^$1 *= *//p" Config/App.xcconfig; }

status=0
for text in "$(setting APP_DISPLAY_NAME)" "$(setting APP_BUNDLE_ID)"; do
    if [ -z "$text" ]; then
        echo "error: Config/App.xcconfig has no APP_DISPLAY_NAME or no APP_BUNDLE_ID" >&2
        exit 1
    fi
    if git grep --untracked --line-number --fixed-strings --ignore-case -e "$text" -- \
        '*.swift' '*.plist' '*.entitlements' '*.xcprivacy' '*.strings' '*.xcstrings' \
        '*.yml' '*.yaml' '*.json' ':!.github'; then
        echo "error: \"$text\" belongs in Config/App.xcconfig only. In Swift, read it from AppIdentity;" \
            "in a property list or project.yml, use \$(APP_DISPLAY_NAME), \$(APP_BUNDLE_ID) or \$(APP_GROUP_ID)." >&2
        status=1
    fi
done

git ls-files -z --cached --others --exclude-standard '*.plist' '*.entitlements' '*.xcprivacy' |
    xargs -0 plutil -lint -s || status=1
exit $status
