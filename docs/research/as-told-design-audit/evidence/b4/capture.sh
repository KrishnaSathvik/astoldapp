#!/bin/zsh
# usage: capture.sh <derivedData> <outDir> <udid> <devname> <appearance> [ax] [only-testing...]
DD=$1; OUT=$2; UDID=$3; DEV=$4; APP=$5; AX=$6; shift 6
cd "/Users/krishnasathvikmantripragada/iOS apps/as told"
xcrun simctl boot $UDID 2>/dev/null; xcrun simctl bootstatus $UDID -b >/dev/null
xcrun simctl ui $UDID appearance $APP
xcrun simctl status_bar $UDID override --time 9:41 --batteryState charged --batteryLevel 100 --cellularBars 4 --wifiBars 3
xcrun simctl privacy $UDID revoke microphone com.astold.app 2>/dev/null
PFX=$DEV-$APP; [ "$AX" = "1" ] && PFX=$DEV-ax5-$APP
ONLY=(); for t in "$@"; do ONLY+=("-only-testing:YourlyUITests/B4EvidenceCaptureUITests/$t"); done
[ ${#ONLY} -eq 0 ] && ONLY=("-only-testing:YourlyUITests/B4EvidenceCaptureUITests")
TEST_RUNNER_B4_CAPTURE_DIR=$OUT TEST_RUNNER_B4_CAPTURE_PREFIX=$PFX TEST_RUNNER_B4_CAPTURE_AX=$AX \
xcodebuild test-without-building -project Yourly.xcodeproj -scheme Yourly -configuration Debug \
  -destination "platform=iOS Simulator,id=$UDID" -derivedDataPath $DD -parallel-testing-enabled NO \
  "${ONLY[@]}" 2>&1 | grep -E "Test Case.*(passed|failed)|error:|\*\* TEST" 
