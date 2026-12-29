#!/bin/sh
# Build the Linux 4.19.191 kernel of the OPPO Reno5 F (CPH2217, MT6779) with the
# patches of this repository applied. Works the same locally and in CI.
#
# Usage:
#   ./build.sh [path-to-work-directory]
# With no argument it downloads and builds everything in ./work. The source
# archive of a release already has the sources in there.

set -eu

umask 022

GITHUB="https://github.com/oppo-source"
KERNEL_REPO="$GITHUB/android_kernel_oppo_mt6779.git"
KERNEL_COMMIT="235dfa346382bc864a73f37d2753cd491a072570"
MODULES_REPO="$GITHUB/android_kernel_modules_oppo_mt6779.git"
MODULES_COMMIT="254995e7a3b5c911836c70ffea7f7c5fec55369a"
# The release for the MT6779 leaves out some vendor files that its kernel
# refers to. The release for the MT6765 of the same Android version has them.
EXTRA_REPO="$GITHUB/android_kernel_modules_oppo_mt6765.git"
EXTRA_COMMIT="912e24f36e19e2703f46bd2004bca727ca67410d"
CLANG_VERSION="clang-r433403b"
CLANG_COMMIT="529a8adc22e54aecc2278960d1a6d84967fb7318"
CLANG_URL="https://android.googlesource.com/platform/prebuilts/clang/host/linux-x86/+archive/$CLANG_COMMIT/$CLANG_VERSION.tar.gz"
DEFCONFIG="k79v1_64_defconfig"

HERE=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
mkdir -p "${1:-"$HERE/work"}"
WORK=$(CDPATH= cd -- "${1:-"$HERE/work"}" && pwd)
KERNEL="$WORK/tree/kernel-4.19"
OUT="$WORK/out"

# fetch <url> <commit> <directory>
fetch() {
	[ "$(cat "$3.commit" 2>/dev/null)" = "$2" ] && return
	echo ">> fetching $1"
	git init -q "$3"
	git -C "$3" fetch -q --depth 1 "$1" "$2"
	git -C "$3" checkout -q --detach FETCH_HEAD
	echo "$2" > "$3.commit"
}

fetch "$KERNEL_REPO" "$KERNEL_COMMIT" "$WORK/src/kernel"
fetch "$MODULES_REPO" "$MODULES_COMMIT" "$WORK/src/modules"
fetch "$EXTRA_REPO" "$EXTRA_COMMIT" "$WORK/src/modules-mt6765"

if [ ! -x "$WORK/clang/bin/clang" ]; then
	echo ">> downloading $CLANG_VERSION"
	curl -fsSL --retry 3 -o "$WORK/clang.tar.gz" "$CLANG_URL"
	mkdir -p "$WORK/clang"
	tar -xzf "$WORK/clang.tar.gz" -C "$WORK/clang"
	rm "$WORK/clang.tar.gz"
fi

echo ">> assembling the source tree"
rm -rf "$WORK/tree" "$OUT"
mkdir -p "$WORK/tree"
cp -a --reflink=auto "$WORK/src/kernel" "$KERNEL"
rm -rf "$KERNEL/.git"
cp -a --reflink=auto "$WORK/src/modules-mt6765/vendor" "$WORK/tree/vendor"
cp -a --reflink=auto --remove-destination "$WORK/src/modules/vendor/." "$WORK/tree/vendor/"
# The kernel reaches the vendor files through this name.
ln -sfn tree "$WORK/vnd"

echo ">> applying the patches"
for p in "$HERE"/patches/*.patch; do
	patch -d "$KERNEL" -p1 --forward < "$p"
done
for p in "$HERE"/patches/vendor/*.patch; do
	patch -d "$WORK/tree" -p1 --forward < "$p"
done

export PATH="$WORK/clang/bin:$PATH"
export LD_LIBRARY_PATH="$WORK/clang/lib64"

kmake() {
	make -C "$KERNEL" O="$OUT" ARCH=arm64 LLVM=1 LLVM_IAS=1 CC=clang LD=ld.lld \
		CROSS_COMPILE=aarch64-linux-gnu- CLANG_TRIPLE=aarch64-linux-gnu- \
		KBUILD_BUILD_USER=build KBUILD_BUILD_HOST=localhost "$@"
}

echo ">> configuring"
kmake "$DEFCONFIG"
for option in SCHED_FLOW DEFAULT_BBR NET_SCH_AUTOSHAPE MQ_IOSCHED_KYBER LRU_GEN_ENABLED; do
	grep -q "^CONFIG_$option=y" "$OUT/.config"
done

echo ">> building"
kmake -j"$(nproc)" KCFLAGS="-Wno-error=unused-but-set-variable -Wno-error=strict-prototypes -Wno-error=void-pointer-to-int-cast -Wno-error=pointer-to-int-cast" \
	Image.gz mediatek/mt6779.dtb modules

echo ">> done; artifacts in $OUT"
ls -l "$OUT/arch/arm64/boot/Image.gz"
sha256sum "$OUT/arch/arm64/boot/Image.gz"
