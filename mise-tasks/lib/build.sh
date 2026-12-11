# shellcheck shell=bash
# Sourced by the tasks that build the release APK (local:deploy-apk and
# local:create-release), after lib/version.sh. Not a task: mise runs only the
# executable files. The paths are in the folder of the app.

RELEASE_APK_PATH="build/app/outputs/flutter-apk/app-release.apk"

# Builds the release APK (arm64) with the git version.
build_release_apk() {
  # No Podcast Index key in the APK: the user enters it in the settings.
  flutter build apk --release --target-platform android-arm64 \
    --build-name="${VERSION}" --build-number="${BUILD_NUMBER}" \
    --dart-define=APP_VERSION="${VERSION}" "${BUILD_DEFINES[@]}"
  echo "${APP_NAME} ${VERSION} (${BUILD_NUMBER}): ${RELEASE_APK_PATH}"
}
