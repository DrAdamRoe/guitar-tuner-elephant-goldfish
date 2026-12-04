# Sourced by the other scripts. Exports SWIFT: the pinned Swift 6.4.2
# toolchain on the Linux VM if it is installed there, otherwise `swift` on
# PATH (the Mac's Xcode toolchain).
_pinned="$HOME/.local/share/swift-6.4.2/usr/bin/swift"
if [ "$(uname -s)" = "Linux" ] && [ -x "$_pinned" ]; then
  SWIFT="$_pinned"
else
  SWIFT="swift"
fi
export SWIFT
unset _pinned
