#!/bin/bash

# Arx Release Build Script
# This script builds, signs, notarizes, and creates a DMG for distribution

set -e

# Configuration
APP_NAME="Arx"
BUNDLE_ID="com.arx.app"
PROJECT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
BUILD_DIR="$PROJECT_DIR/build"
RELEASE_DIR="$PROJECT_DIR/release"
DMG_NAME="Arx-1.0.0"

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

echo -e "${GREEN}=== Arx Release Build ===${NC}"
echo "Project: $PROJECT_DIR"

# Check for Developer ID certificate
echo -e "\n${YELLOW}Checking signing identity...${NC}"
DEVELOPER_ID=$(security find-identity -v -p codesigning | grep "Developer ID Application" | head -1 | awk -F'"' '{print $2}')

if [ -z "$DEVELOPER_ID" ]; then
    echo -e "${RED}ERROR: No 'Developer ID Application' certificate found.${NC}"
    echo ""
    echo "To distribute apps outside the Mac App Store, you need:"
    echo "1. An Apple Developer Program membership (\$99/year)"
    echo "2. A 'Developer ID Application' certificate"
    echo ""
    echo "Steps to create the certificate:"
    echo "1. Go to https://developer.apple.com/account"
    echo "2. Navigate to Certificates, Identifiers & Profiles"
    echo "3. Click '+' to create a new certificate"
    echo "4. Select 'Developer ID Application'"
    echo "5. Follow the instructions to create a CSR and download the certificate"
    echo "6. Double-click the downloaded certificate to install it in Keychain"
    echo ""
    echo "For now, building without notarization (app will show Gatekeeper warning)..."
    SIGN_IDENTITY="-"
    NOTARIZE=false
else
    echo -e "${GREEN}Found: $DEVELOPER_ID${NC}"
    SIGN_IDENTITY="$DEVELOPER_ID"
    NOTARIZE=true
fi

# Clean build directory
echo -e "\n${YELLOW}Cleaning build directories...${NC}"
rm -rf "$BUILD_DIR"
rm -rf "$RELEASE_DIR"
mkdir -p "$BUILD_DIR"
mkdir -p "$RELEASE_DIR"

# Build the app
echo -e "\n${YELLOW}Building $APP_NAME...${NC}"
xcodebuild -project "$PROJECT_DIR/Arx.xcodeproj" \
    -scheme Arx \
    -configuration Release \
    -derivedDataPath "$BUILD_DIR" \
    CODE_SIGN_IDENTITY="$SIGN_IDENTITY" \
    OTHER_CODE_SIGN_FLAGS="--timestamp" \
    build

APP_PATH="$BUILD_DIR/Build/Products/Release/Arx.app"

if [ ! -d "$APP_PATH" ]; then
    echo -e "${RED}ERROR: Build failed - app not found${NC}"
    exit 1
fi

echo -e "${GREEN}Build successful!${NC}"

# Sign the app (if we have Developer ID)
if [ "$NOTARIZE" = true ]; then
    echo -e "\n${YELLOW}Signing app with Developer ID...${NC}"
    codesign --force --deep --timestamp \
        --options runtime \
        --sign "$DEVELOPER_ID" \
        "$APP_PATH"

    # Verify signature
    echo -e "\n${YELLOW}Verifying signature...${NC}"
    codesign --verify --verbose "$APP_PATH"
fi

# Create DMG
echo -e "\n${YELLOW}Creating DMG...${NC}"
DMG_PATH="$RELEASE_DIR/$DMG_NAME.dmg"
DMG_TEMP="$BUILD_DIR/dmg_temp"

mkdir -p "$DMG_TEMP"
cp -R "$APP_PATH" "$DMG_TEMP/"

# Create symlink to Applications folder
ln -s /Applications "$DMG_TEMP/Applications"

# Create DMG
hdiutil create -volname "$APP_NAME" \
    -srcfolder "$DMG_TEMP" \
    -ov -format UDZO \
    "$DMG_PATH"

echo -e "${GREEN}DMG created: $DMG_PATH${NC}"

# Notarize (if we have Developer ID)
if [ "$NOTARIZE" = true ]; then
    echo -e "\n${YELLOW}Notarizing DMG...${NC}"
    echo "This may take a few minutes..."

    # You need to create an app-specific password at appleid.apple.com
    # and store it in Keychain with:
    # xcrun notarytool store-credentials "notarytool-profile" --apple-id "apple@latzel.me" --team-id "YOUR_TEAM_ID"

    xcrun notarytool submit "$DMG_PATH" \
        --keychain-profile "notarytool-profile" \
        --wait

    # Staple the notarization ticket
    echo -e "\n${YELLOW}Stapling notarization ticket...${NC}"
    xcrun stapler staple "$DMG_PATH"

    echo -e "${GREEN}Notarization complete!${NC}"
fi

# Final output
echo -e "\n${GREEN}=== Build Complete ===${NC}"
echo "App: $APP_PATH"
echo "DMG: $DMG_PATH"

if [ "$NOTARIZE" = false ]; then
    echo -e "\n${YELLOW}NOTE: App is NOT notarized.${NC}"
    echo "Users will see a Gatekeeper warning when opening."
    echo "To remove the warning, notarize with a Developer ID certificate."
fi
