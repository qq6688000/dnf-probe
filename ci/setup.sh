#!/bin/bash
set -euo pipefail
[ "$(uname -s)" = Darwin ]
xcodebuild -version
xcrun --sdk iphoneos clang --version
brew install ldid dpkg gnu-tar
sudo mkdir -p /opt/theos
sudo chown "$(id -u):$(id -g)" /opt/theos
git -C /opt/theos init
git -C /opt/theos remote add origin https://github.com/roothide/theos.git
git -C /opt/theos fetch --depth 1 origin 958fea4f779943505b15b93c88bb4db8d97b346d
git -C /opt/theos checkout --detach FETCH_HEAD
git -C /opt/theos submodule update --init --recursive --depth 1
mkdir -p dist
xcrun --sdk iphoneos clang --version > dist/apple-compiler.txt
xcrun --sdk iphoneos --show-sdk-version > dist/sdk-version.txt
git -C /opt/theos rev-parse HEAD > dist/theos-commit.txt
git -C /opt/theos submodule status --recursive > dist/theos-submodules.txt
printf '%s/libexec/gnubin\n' "$(brew --prefix gnu-tar)" >> "$GITHUB_PATH"
