# shellcheck shell=bash
# Sourced by the tasks that put the app on the phone (apk, profile). Not a
# task: mise runs only the executable files.

PACKAGE="me.kevinlot.podkast"

# Prints the versionCode of the app on the phone <serial>, or nothing.
installed_build() {
  local serial=$1
  # adb has no long form of -s.
  adb -s "${serial}" shell dumpsys package "${PACKAGE}" \
    | sed --quiet --regexp-extended 's/.*versionCode=([0-9]+).*/\1/p' | head --lines=1
}

# Prints the serial of the one connected phone, or nothing.
phone_serial() {
  if ! command -v adb >/dev/null; then
    return
  fi
  adb get-serialno 2>/dev/null | grep --invert-match --line-regexp 'unknown' || true
}
