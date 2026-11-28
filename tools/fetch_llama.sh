#!/usr/bin/env sh
# Downloads the pinned llama.cpp sources into the native plugin. CI runs this automatically.
set -e
TAG="${LLAMA_CPP_TAG:-b6000}"
DEST="packages/superapi_llama/src/llama.cpp"
rm -rf "$DEST"
git clone --depth 1 --branch "$TAG" https://github.com/ggml-org/llama.cpp "$DEST"
rm -rf "$DEST/.git"
echo "llama.cpp $TAG ready in $DEST"

# Android's libc has no posix_madvise()/POSIX_MADV_* constants (this broke the CI build in llama-mmap.cpp).
# madvise()/MADV_* are the same calls and exist on every Android API level.
MM="$DEST/src/llama-mmap.cpp"
sed -i.bak -e 's/posix_madvise/madvise/g' -e 's/POSIX_MADV_/MADV_/g' "$MM"
rm -f "$MM.bak"
if grep -q "POSIX_MADV" "$MM"; then echo "patch failed: POSIX_MADV still present in $MM" && exit 1; fi
echo "patched $MM for Android"
