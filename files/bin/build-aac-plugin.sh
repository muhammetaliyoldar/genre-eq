#!/bin/bash
# Ubuntu'nun PipeWire'ında Bluetooth AAC codec eklentisi yok (fdk-aac lisansı). Kurulu PipeWire sürümünün
# kaynağından yalnız AAC eklentisini derleyip sisteme kopyalar; AAC destekli kulaklıklar (FreeBuds gibi) SBC
# yerine AAC kullanır. PipeWire güncellenince --force ile tekrar çalıştır. sudo yalnız paket kurulumu ve kopyada.
set -e

say()  { printf '\033[1;32m==>\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33m!!\033[0m %s\n' "$*"; }

NEED=""
command -v gcc >/dev/null || NEED="gcc"
command -v curl >/dev/null || NEED="$NEED curl"
if [ -n "$NEED" ]; then
    say "Derleme için kuruluyor (sudo gerekli):$NEED"
    sudo apt-get install -y $NEED
fi

MA=$(gcc -print-multiarch)
PLUGIN_DIR=/usr/lib/$MA/spa-0.2/bluez5
NAME=libspa-codec-bluez5-aac.so
if [ -f "$PLUGIN_DIR/$NAME" ] && [ "$1" != --force ]; then
    say "AAC eklentisi zaten kurulu: $PLUGIN_DIR/$NAME (yeniden derlemek için --force)"
    exit 0
fi

V=$(dpkg-query -W -f='${Version}' libspa-0.2-bluetooth 2>/dev/null) || {
    warn "libspa-0.2-bluetooth kurulu değil (PipeWire Bluetooth desteği), AAC eklentisi derlenmedi"
    exit 1
}
V=${V#*:}  # 1.6.2-1ubuntu1.3 -> 1.6.2 (epoch ve Debian sürümü atılır)
V=${V%%-*}

# Eklenti çalışırken libfdk-aac.so.2'yi yükler
if ! dpkg -s libfdk-aac2 >/dev/null 2>&1; then
    say "libfdk-aac2 kuruluyor (sudo gerekli)"
    sudo apt-get install -y libfdk-aac2 || {
        warn "libfdk-aac2 kurulamadı: multiverse deposu açık olmalı (sudo add-apt-repository multiverse)"
        exit 1
    }
fi

WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT
mkdir "$WORK/src" "$WORK/dl" "$WORK/hdr" "$WORK/out"
SRC="$WORK/src/pipewire-$V"
HDR="$WORK/hdr"

say "PipeWire $V kaynağı indiriliyor"
curl -fsSL "https://gitlab.freedesktop.org/pipewire/pipewire/-/archive/$V/pipewire-$V.tar.gz" | tar -xz -C "$WORK/src"

# Başlık dosyaları root'suz: -dev paketleri kurulmaz, yalnız açılır
say "Başlık dosyaları indiriliyor (libfdk-aac-dev, libbluetooth-dev)"
(cd "$WORK/dl" && apt-get download libfdk-aac-dev libbluetooth-dev)
for deb in "$WORK"/dl/*.deb; do dpkg-deb -x "$deb" "$HDR"; done

say "AAC eklentisi derleniyor"
cd "$WORK/out"
gcc -std=gnu17 -O2 -fPIC -shared -fvisibility=hidden -DCODEC_PLUGIN -D_GNU_SOURCE \
    -I"$SRC/spa/include" -I"$HDR/usr/include" \
    "$SRC/spa/plugins/bluez5/a2dp-codec-aac.c" "$SRC/spa/plugins/bluez5/media-codecs.c" \
    "/usr/lib/$MA/libfdk-aac.so.2" -Wl,-z,defs -lm -o "$WORK/out/$NAME"
# PipeWire eklentiyi bu sembolle yükler (LDAC eklentisiyle aynı dışa aktarımlar)
if ! nm -D --defined-only "$WORK/out/$NAME" | grep -qw spa_handle_factory_enum; then
    warn "Derlenen eklenti spa_handle_factory_enum dışa vermiyor, kurulmadı"
    exit 1
fi

install -Dm 644 "$WORK/out/$NAME" ~/.local/share/pipewire-aac/$NAME  # yedek
say "Eklenti kopyalanıyor (sudo gerekli): $PLUGIN_DIR/$NAME"
sudo install -m 644 "$WORK/out/$NAME" "$PLUGIN_DIR/$NAME"

say "AAC eklentisi kuruldu (PipeWire $V). Devreye girmesi için:"
echo "    1) systemctl --user restart pipewire wireplumber"
echo "    2) Kulaklığın bağlantısını kesip yeniden bağla (WirePlumber yeniden başlayınca A2DP profilleri yeniden bağlanana kadar görünmüyor)"
echo "    3) Spotify'ı kapatıp aç (pipewire-pulse yeniden başlayınca sesi kopuyor)"
echo "    PipeWire güncellenince tekrar derle: $0 --force"
