#!/bin/bash
set -euo pipefail
project_root="$(cd "$(dirname "$0")/.." && pwd)"
cd "$project_root"
sdk_path="${ANDROID_HOME:-$HOME/Library/Android/sdk}"
java_path="${JAVA_HOME:-/Applications/Android Studio.app/Contents/jbr/Contents/Home}"
build_tools="${ANDROID_BUILD_TOOLS:-$sdk_path/build-tools/36.0.0}"
android_jar="${ANDROID_JAR:-$sdk_path/platforms/android-37.0/android.jar}"
out="$project_root/Build/Android"
mkdir -p "$out/classes" "$out/generated" "$out/dex" Build/Dependencies
for artifact in bcprov bcutil bctls; do
  if [[ ! -s "Build/Dependencies/$artifact.jar" ]]; then
    curl -fL --retry 2 "https://repo.maven.apache.org/maven2/org/bouncycastle/${artifact}-jdk18on/1.83/${artifact}-jdk18on-1.83.jar" -o "Build/Dependencies/$artifact.jar"
  fi
done
"$build_tools/aapt2" compile --dir Android/res -o "$out/resources.zip"
mkdir -p "$out/license-assets"
cp LICENSE "$out/license-assets/SideLink-MIT.txt"
"$build_tools/aapt2" link -o "$out/unsigned.apk" --manifest Android/AndroidManifest.xml -I "$android_jar" -A Android/assets -A "$out/license-assets" --java "$out/generated" "$out/resources.zip"
"$java_path/bin/javac" --release 8 -cp "$android_jar:Build/Dependencies/*" -d "$out/classes" "$out/generated/app/sidelink/receiver/R.java" Android/src/app/sidelink/receiver/*.java
"$java_path/bin/jar" cf "$out/classes.jar" -C "$out/classes" .
"$java_path/bin/java" -Xmx3g -cp "$build_tools/lib/d8.jar" com.android.tools.r8.D8 --min-api 26 --lib "$android_jar" --output "$out/dex" "$out/classes.jar" Build/Dependencies/bcprov.jar Build/Dependencies/bcutil.jar Build/Dependencies/bctls.jar
(cd "$out/dex" && zip -q -u "$out/unsigned.apk" ./*.dex)
"$build_tools/zipalign" -f 4 "$out/unsigned.apk" "$out/aligned.apk"
# Persist the preview signing identity outside source control so updates can install in place.
if [[ ! -f "$out/preview.keystore" ]]; then
  "$java_path/bin/keytool" -genkeypair -keystore "$out/preview.keystore" -storepass android -keypass android -alias sidelink-preview -keyalg RSA -keysize 3072 -validity 10000 -dname 'CN=SideLink Local Preview'
fi
"$java_path/bin/java" -jar "$build_tools/lib/apksigner.jar" sign --ks "$out/preview.keystore" --ks-pass pass:android --out Build/SideLink-Android-0.3.3-preview.apk "$out/aligned.apk"
"$java_path/bin/java" -jar "$build_tools/lib/apksigner.jar" verify --verbose Build/SideLink-Android-0.3.3-preview.apk
