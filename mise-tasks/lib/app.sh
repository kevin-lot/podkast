# shellcheck shell=bash
# Sourced first by the tasks of one app (local:*). Not a task: mise runs only
# the executable files.

# The mise.toml of each app folder sets APP_DIR, APP_NAME, APP_PACKAGE and
# APP_TAG_PREFIX. At the root, they are not set.
if [[ -z "${APP_DIR:-}" || -z "${APP_NAME:-}" || -z "${APP_PACKAGE:-}" || -z "${APP_TAG_PREFIX:-}" ]]; then
  echo "Run this task in the folder of an app: cd apps/podkast" >&2
  exit 1
fi
# The prefix goes into a regular expression (lib/version.sh).
if [[ ! "${APP_TAG_PREFIX}" =~ ^[a-z][a-z-]*$ ]]; then
  echo "APP_TAG_PREFIX has only small letters and dashes: ${APP_TAG_PREFIX}" >&2
  exit 1
fi
# From a subfolder too: the paths of the tasks are in the app folder.
cd "${APP_DIR}" || exit 1
# The values of the build that stay out of git, for example the token of an
# API (.gitignore). Without the file, the app builds without them.
# shellcheck disable=SC2034 # Read by the tasks that source this file.
BUILD_DEFINES=()
if [[ -f secrets.json ]]; then
  BUILD_DEFINES+=(--dart-define-from-file=secrets.json)
fi
