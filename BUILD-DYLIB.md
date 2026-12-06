# Dylib-only build

This fork preserves the upstream `DNFProbe.c`, `DNFProbe.plist`, `README.md` and `build.sh` byte-for-byte from commit `b9040a83f5ac38c4141584694f1a61105573d182`.

The added manual GitHub Actions workflow uses Apple's iPhoneOS compiler and pinned Theos. It runs `make all FINALPACKAGE=1`, not `make package`, and produces **only the original arm64 ABI** `DNFProbe.dylib`. No CPU subtype/header rewriting is performed. The binary receives an ad-hoc SHA-256 signature; its Mach-O header, load commands and all CodeDirectory pages are verified without loading the library.

Artifacts contain the dylib plus build logs and verification evidence; `DNFProbe.plist` is retained as the original single-app filter reference. No DEB or IPA is generated. Nothing is installed and no device process is restarted by the workflow.

The probe's gameplay implementation and fixed game-version addresses are unchanged. A successful compile or signature check does not establish compatibility with a particular installed game version or a successful runtime test. Runtime hook support must already be provided by the chosen jailbreak/injection environment.
