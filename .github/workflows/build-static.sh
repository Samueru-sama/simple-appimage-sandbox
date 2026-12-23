#!/bin/sh

# build the static binaries used by the AppImage

set -e

BWRAP_VERSION=v0.11.2
LIBCAP_VERSION=v1.2.78
MAWK_VERSION=1.3.4-20260302

BWRAP_LINK="https://github.com/containers/bubblewrap/archive/refs/tags/$BWRAP_VERSION.tar.gz"
BWRAP_PATCH="https://raw.githubusercontent.com/VHSgunzo/bubblewrap-static/refs/heads/main/bwrap.patch"
LIBCAP_LINK="https://git.kernel.org/pub/scm/libs/libcap/libcap.git"
MAWK_LINK="https://invisible-island.net/archives/mawk/mawk-$MAWK_VERSION.tgz"

SCRIPT_DIR="$(cd "${0%/*}" && echo "$PWD")"
REPO="$(cd "$SCRIPT_DIR/../.." && pwd)"
BUILD_DIR="$(mktemp -d)"

_cleanup() {
	rm -rf "$BUILD_DIR"
}
trap _cleanup INT TERM EXIT

_build_bubblewrap() {
	meson setup build \
		-Dbuildtype=release \
		-Dselinux=disabled \
		-Dsupport_setuid=true \
		-Dtests=false \
		-Dman=disabled \
		-Dc_args='-idirafter /usr/include' \
		-Dc_link_args='-static -s'
	ninja -C build bwrap
}

# build static libcap
git clone \
	--depth 1 \
	--branch "$LIBCAP_VERSION" \
	"$LIBCAP_LINK" \
	"$BUILD_DIR/libcap"
make -C "$BUILD_DIR/libcap/libcap" \
	CC=musl-gcc \
	libcap.a

LIBDIR="$BUILD_DIR/libcap/libcap"
cat > "$BUILD_DIR/libcap.pc" <<-EOF
	prefix=$LIBDIR
	Name: libcap
	Description: libcap
	Version: 2.78
	Libs: -L\${prefix} -lcap
	Cflags: -I\${prefix}/include -I\${prefix}/include/uapi
	EOF
export PKG_CONFIG_PATH="$BUILD_DIR"

# build static bubblewrap and patched bubblewrap
wget \
	--retry-connrefused \
	--tries=30 \
	"$BWRAP_LINK" \
	-O "$BUILD_DIR/bubblewrap.tar.gz"
wget \
	--retry-connrefused \
	--tries=30 \
	"$BWRAP_PATCH" \
	-O "$BUILD_DIR/bwrap.patch"
tar -xzf "$BUILD_DIR/bubblewrap.tar.gz" -C "$BUILD_DIR"

cd "$BUILD_DIR/bubblewrap-${BWRAP_VERSION#v}"
_build_bubblewrap
cp -v build/bwrap "$REPO/AppDir/bin/bwrap"
patch -p1 < "$BUILD_DIR/bwrap.patch"
rm -rf build
_build_bubblewrap
cp -v build/bwrap "$REPO/AppDir/bin/bwrap.patched"

# build static mawk
wget \
	--retry-connrefused \
	--tries=30 \
	"$MAWK_LINK" \
	-O "$BUILD_DIR/mawk.tar.gz"
tar -xzf "$BUILD_DIR/mawk.tar.gz" -C "$BUILD_DIR"

cd "$BUILD_DIR/mawk-$MAWK_VERSION"
./configure \
	CC=musl-gcc \
	CFLAGS='-Os' \
	LDFLAGS='-static -s'
make -j"$(nproc)"
cp -v mawk "$REPO/AppDir/bin/awk"
