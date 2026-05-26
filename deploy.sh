#!/bin/bash

set -e

BUCKET="my-app-builds"
REGION="ap-south-1"

echo "🚀 Building Android APK..."

cd android
./gradlew assembleRelease
cd ..

APK_PATH="android/app/build/outputs/apk/release/app-release.apk"

if [ ! -f "$APK_PATH" ]; then
  echo "❌ APK not found!"
  exit 1
fi

VERSION=$(date +%s)
APK_NAME="app-$VERSION.apk"

echo "☁️ Uploading APK to PRIVATE S3..."

# Upload APK
aws s3 cp "$APK_PATH" "s3://$BUCKET/$APK_NAME"

echo "🔗 Generating secure download URL..."

APK_URL=$(aws s3 presign "s3://$BUCKET/$APK_NAME" --expires-in 604800)

echo "📄 Updating version.json (latest build)..."

cat > version.json <<EOF
{
  "version": $VERSION,
  "apk": "$APK_NAME",
  "url": "$APK_URL"
}
EOF

aws s3 cp version.json "s3://$BUCKET/version.json"

echo "📦 Updating apks.json (build history)..."

# If apks.json exists, download it, else create empty array
aws s3 cp "s3://$BUCKET/apks.json" apks.json 2>/dev/null || echo "[]" > apks.json

# Create new entry safely
NEW_ENTRY=$(cat <<EOF
{
  "version": $VERSION,
  "apk": "$APK_NAME",
  "url": "$APK_URL"
}
EOF
)

# Append new entry using jq
if command -v jq &> /dev/null
then
  jq ". + [$NEW_ENTRY]" apks.json > temp.json && mv temp.json apks.json
else
  echo "❌ jq not installed. Install using: brew install jq"
  exit 1
fi

aws s3 cp apks.json "s3://$BUCKET/apks.json"

echo ""
echo "✅ DEPLOY COMPLETE"
echo ""
echo "📲 Latest APK:"
echo "$APK_URL"
echo ""
echo "📄 Version JSON:"
echo "https://$BUCKET.s3.$REGION.amazonaws.com/version.json"
echo ""
echo "📦 APK LIST:"
echo "https://$BUCKET.s3.$REGION.amazonaws.com/apks.json"
echo ""
