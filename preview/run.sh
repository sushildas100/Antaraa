set -eux
mkdir -p out build
for f in HomeStrings AccountCard; do sed 's/^import AntaraShared$//' AppleApp/Sources/UI/$f.swift > build/$f.swift; done
cp preview/App.swift build/
SDK=$1
if [ $SDK = macosx ]; then T=arm64-apple-macos15.0; APP=build/P.app; B=$APP/Contents/MacOS; R=$APP/Contents/Resources; PL=$APP/Contents/Info.plist; PF=macosx
else T=arm64-apple-ios18.0-simulator; APP=build/P.app; B=$APP; R=$APP; PL=$APP/Info.plist; PF=iphonesimulator; fi
mkdir -p $B $R
mkdir -p build/A.xcassets
cp AppleApp/Assets.xcassets/Contents.json build/A.xcassets/
cp -R AppleApp/Assets.xcassets/account-wall.imageset build/A.xcassets/
if [ $SDK = macosx ]; then MIN=15.0; else MIN=18.0; fi
xcrun actool build/A.xcassets --compile $R --platform $PF --minimum-deployment-target $MIN $([ $SDK = macosx ] && echo "--target-device mac" || echo "--target-device iphone --target-device ipad") --errors --warnings
ls -la $R; test -f $R/Assets.car
cat > $PL <<X
<?xml version="1.0" encoding="UTF-8"?><plist version="1.0"><dict><key>CFBundleIdentifier</key><string>p.preview</string><key>CFBundleExecutable</key><string>P</string><key>CFBundleName</key><string>P</string><key>CFBundlePackageType</key><string>APPL</string><key>CFBundleVersion</key><string>1</string><key>CFBundleShortVersionString</key><string>1</string><key>UILaunchScreen</key><dict/><key>UIApplicationSceneManifest</key><dict><key>UIApplicationSupportsMultipleScenes</key><false/></dict><key>UIDeviceFamily</key><array><integer>1</integer><integer>2</integer></array><key>MinimumOSVersion</key><string>18.0</string></dict></plist>
X
xcrun --sdk $PF swiftc -swift-version 5 -parse-as-library -target $T -o $B/P build/*.swift
codesign -s - --force $APP
if [ $SDK = macosx ]; then
i=0; for m in "-look light -card 1" "-look dark -card 2" "-look dark" "-look light"; do i=$((i+1)); open -n $APP --args $m; sleep 7; screencapture -x out/mac-$i.png; pkill -x P; sleep 1; done
else
  dev() { xcrun simctl list devices available -j | python3 -c "import json,sys;d=json.load(sys.stdin)['devices'];c=[(k,x['udid']) for k,v in sorted(d.items()) if 'iOS' in k for x in v if x['name'].startswith('$1') and 'Max' not in x['name']];print(c[-1][1])"; }
  D=$(dev "$2"); xcrun simctl boot $D; xcrun simctl bootstatus $D -b; date; xcrun simctl install $D $APP
  N=$3
  snap() { n=$1; shift; xcrun simctl launch --terminate-running-process $D p.preview "$@"; sleep 6; xcrun simctl io $D screenshot out/$N-$n.png; date; }
xcrun simctl ui $D appearance light; snap card1 -card 1; snap card3 -card 3
  snap home; snap home-scroll -scroll 420
  xcrun simctl ui $D appearance dark; snap card1-dark -card 1
  if [ $N = iphone ]; then snap manage-dark -card 2 -manage 1; snap rtl -card 2 -AppleLanguages "(ar)" -AppleTextDirection YES -NSForceRightToLeftWritingDirection YES; fi; snap home-dark
fi
