# shellcheck shell=bash
# Sourced by the build tasks (local:*), after lib/app.sh: sets VERSION and
# BUILD_NUMBER from git. Not a task: mise runs only the executable files.

# The version is the last tag <APP_TAG_PREFIX>MAJOR.MINOR.PATCH of the app
# (git describe): a tagged commit is that version, a later one
# MAJOR.MINOR.PATCH-<commits since>-g<hash>, with -dirty when tracked files
# have changes; 0.0.0 before the first tag. The commits of all the apps count.
DESCRIBED=$(git describe --tags --match "${APP_TAG_PREFIX}*" --long --dirty 2>/dev/null || true)
PATTERN="^${APP_TAG_PREFIX}([0-9]+)\.([0-9]+)\.([0-9]+)-([0-9]+)-g([0-9a-f]+)(-dirty)?\$"
MAJOR=0
MINOR=0
PATCH=0
COMMITS=$(git rev-list --count HEAD)
HASH=$(git rev-parse --short HEAD)
# As git describe --dirty: changes to tracked files.
DIRTY=$(git diff --quiet HEAD || echo "-dirty")
if [[ -n "${DESCRIBED}" ]]; then
  if [[ ! "${DESCRIBED}" =~ ${PATTERN} ]]; then
    echo "Tag not ${APP_TAG_PREFIX}MAJOR.MINOR.PATCH: ${DESCRIBED}" >&2
    exit 1
  fi
  MAJOR=${BASH_REMATCH[1]}
  MINOR=${BASH_REMATCH[2]}
  PATCH=${BASH_REMATCH[3]}
  COMMITS=${BASH_REMATCH[4]}
  HASH=${BASH_REMATCH[5]}
  DIRTY=${BASH_REMATCH[6]}
fi
VERSION="${MAJOR}.${MINOR}.${PATCH}"
if ((COMMITS > 0)) && [[ -n "${DESCRIBED}" ]]; then
  VERSION="${VERSION}-${COMMITS}-g${HASH}"
fi
VERSION="${VERSION}${DIRTY}"

# The build number (Android's versionCode, at most 2 100 000 000) is the
# version: MAJOR·10^7 + MINOR·10^5 + PATCH·10^3 + commits since the tag.
# 1.2.3 is 10203000, 4 commits later 10203004: it grows with every version
# and every commit, so the phone accepts each build as an update.
if ((MAJOR > 209 || MINOR > 99 || PATCH > 99 || COMMITS > 999)); then
  echo "Out of the build number's range: ${VERSION} (${COMMITS} commits)" >&2
  exit 1
fi
# shellcheck disable=SC2034 # Read by the tasks that source this file.
BUILD_NUMBER=$((MAJOR * 10000000 + MINOR * 100000 + PATCH * 1000 + COMMITS))
