#!/bin/bash
# genre-eq: Bluetooth kulaklık için Ubuntu/PipeWire düzeltmeleri, kulaklığa göre EasyEffects tür presetleri
# (profiller: Arctis Nova 3P, FreeBuds Pro 5), Spotify tür takibi, hızlı preset geçişi ve Dynamic Music Pill.
# Hangilerinin kurulacağını başta sorar. Normal kullanıcı olarak çalıştır (sudo ile DEĞİL);
# gerektiğinde sudo kendisi sorulur.
set -e

DIR="$(cd "$(dirname "$0")" && pwd)/files"
PRESET="Genel"                                 # açılışta ve kulaklık bağlanınca yüklenen
LEGACY_PRESETS=("Ana - HipHop House" "Rap - HipHop" "Genel Muzik" "Rap" "Tekno - Rave" "House - Disco")  # eski sürümlerin adları

say()  { printf '\033[1;32m==>\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33m!!\033[0m %s\n' "$*"; }
ask()  { local c; read -rp $'\033[1;36m??\033[0m '"$1 [E/h] " c; [[ ! "$c" =~ ^[HhNn] ]]; }  # Enter = evet

if [ "$(id -u)" -eq 0 ]; then
    echo "Bu scripti sudo ile değil, normal kullanıcı olarak çalıştır." >&2
    exit 1
fi

echo "Hangi parçalar kurulsun? (Enter = evet, h = hayır)"
ask "Bağlantı düzeltmeleri: güç tasarrufu kapalı, otomatik bağlanma, codec ayarı" && DO_BT=1
# Codec listesi WirePlumber'da bilgisayar başına tek ayar (kulaklık başına olmuyor)
[ -n "$DO_BT" ] && ask "  Bu bilgisayara Arctis Nova 3P bağlanacak mı? (codec SBC'ye kilitlenir: Arctis LDAC/aptX sorgusunda kapanıyor; FreeBuds da SBC'ye düşer. Hayır: kulaklığın sunduğu en iyi codec)" && ARCTIS=1
[ -n "$ARCTIS" ] && ask "  Bluetooth mikrofonu kapatılsın mı? (test edilen ayar; açık kalırsa kopmalar geri gelebilir)" && MIC_OFF=1
# Ubuntu'nun PipeWire'ında AAC eklentisi yok (fdk-aac lisansı); FreeBuds Pro 5 bilgisayara yalnız SBC ve AAC sunuyor
[ -n "$DO_BT" ] && [ -z "$ARCTIS" ] && command -v apt-get >/dev/null && \
    ! compgen -G '/usr/lib/*/spa-0.2/bluez5/libspa-codec-bluez5-aac.so' >/dev/null && \
    ask "  AAC eklentisi derlensin mi? (FreeBuds gibi AAC destekli kulaklıklar SBC yerine AAC kullanır; PipeWire kaynağı indirilir, sudo ister)" && DO_AAC=1
ask "Ses presetleri: EasyEffects, tür presetleri ve Ctrl+Alt kısayolları" && DO_EE=1
[ -n "$DO_EE" ] && ask "  Spotify'da çalan şarkının türüne göre preset kendiliğinden değişsin mi? (sanatçı ve şarkı adı Deezer ve MusicBrainz'e sorulur)" && DO_GENRE=1
if [ -n "$DO_GENRE" ]; then
    # Menüdeki "en çok dinlenen 5" nereden gelsin; sonradan menüdeki "Kaynak"tan değiştirilebilir
    [ -f ~/.config/spotify-genre-preset/spotify.json ] && MODE_DEFAULT=2 || MODE_DEFAULT=1
    echo "    Menüdeki 'en çok dinlenen 5' nereden gelsin? (istediğin türü sonra menüden sabitleyebilirsin)"
    echo "      1) Bu bilgisayardaki dinlemelerim  2) Spotify hesabım (tüm cihazlar, Premium)"
    read -rp $'\033[1;36m??\033[0m '"  Seçim [$MODE_DEFAULT]: " c || c=""
    case "${c:-$MODE_DEFAULT}" in 2) MODE=hesap ;; *) MODE=cihaz ;; esac
fi
command -v gnome-shell >/dev/null && ask "Dynamic Music Pill: üst barda şarkı kontrolü ve görselleştirici" && DO_PILL=1

# 0) Gerekli paketler: curl (uzantı indirme), EasyEffects + LSP eklentileri
[ -n "$DO_EE$DO_PILL" ] && ! command -v curl >/dev/null && { say "curl kuruluyor (sudo gerekli)"; sudo apt-get install -y curl; }
if [ -n "$DO_EE" ] && ! command -v easyeffects >/dev/null && ! flatpak info com.github.wwmm.easyeffects >/dev/null 2>&1; then
    if command -v apt-get >/dev/null; then
        say "EasyEffects ve LSP eklentileri kuruluyor (sudo gerekli)"
        sudo apt-get install -y easyeffects lsp-plugins-lv2
    else
        warn "apt yok: EasyEffects'i ve lsp-plugins'i dağıtımının paket yöneticisiyle kur, sonra scripti tekrar çalıştır"
    fi
fi
# Bazı alt tür presetlerindeki Bass Enhancer ve Stereo Tools Calf eklentisi; yoksa EasyEffects onları atlar
if [ -n "$DO_EE" ] && command -v apt-get >/dev/null && ! dpkg -s calf-plugins >/dev/null 2>&1; then
    say "Calf eklentileri kuruluyor (sudo gerekli): alt tür presetlerinde bass enhancer ve stereo genişlik"
    sudo apt-get install -y calf-plugins
fi

if [ -n "$DO_BT" ]; then
    # 1) Güç tasarrufu
    #    - btusb autosuspend: Bluetooth USB adaptörü uykuya geçip bağlantıyı düşürmesin (her bilgisayarda)
    #    - rtw88/rtw89 + NetworkManager: Realtek WiFi/BT kombo kartında firmware güç tasarrufu modundan
    #      çıkamıyor, WiFi/BT anten paylaşımı bozulup ses cızırtılı/kesik geliyor (sadece bu kartlarda)
    say "Bluetooth USB güç tasarrufu kapatılıyor (sudo gerekli)"
    sudo install -m 644 "$DIR/modprobe/btusb.conf" /etc/modprobe.d/btusb.conf
    RTW=""
    for m in rtw88 rtw89; do
        if [ -d /sys/module/${m}_core ]; then RTW=$m; fi
    done
    if [ -n "$RTW" ]; then
        say "Realtek $RTW WiFi kartı bulundu: sürücü ve WiFi güç tasarrufu kapatılıyor"
        sudo install -m 644 "$DIR/modprobe/$RTW.conf" /etc/modprobe.d/$RTW.conf
        sudo install -m 644 "$DIR/networkmanager/wifi-powersave-off.conf" \
            /etc/NetworkManager/conf.d/wifi-powersave-off.conf
        NEED_REBOOT=1
    else
        say "Realtek rtw88/rtw89 WiFi kartı yok, WiFi düzeltmeleri atlandı (bu bilgisayarda gerekmiyor)"
    fi

    # 2) WirePlumber: Arctis varsa sadece SBC; mikrofon kapatılırsa ayrıca sadece A2DP. Format sürüme göre
    #    değişiyor. İki dosyadan biri kurulur, diğeri silinir (ikisi birden yüklenirse mikrofon kapalı kalır).
    #    Arctis yoksa ikisi de silinir: WirePlumber varsayılanı, kulaklığın desteklediği en iyi codec.
    rm -f ~/.config/wireplumber/bluetooth.lua.d/51-arctis-{a2dp,sbc}-only.lua \
          ~/.config/wireplumber/wireplumber.conf.d/51-arctis-{a2dp,sbc}-only.conf
    [ -n "$MIC_OFF" ] && WP_FILE=51-arctis-a2dp-only || WP_FILE=51-arctis-sbc-only
    WP_VER=$(wireplumber --version 2>/dev/null | grep -oE '[0-9]+\.[0-9]+' | head -1)
    if [ -z "$ARCTIS" ]; then
        say "Codec kilidi yok: kulaklığın sunduğu en iyi codec kullanılır (FreeBuds Pro 5: AAC eklentisi varsa AAC, yoksa SBC)"
    elif [ -z "$WP_VER" ]; then
        warn "WirePlumber bulunamadı, Bluetooth codec ayarı atlandı"
    elif [ "$WP_VER" = 0.4 ]; then
        say "WirePlumber 0.4 -> Lua ayarı kuruluyor ($WP_FILE)"
        install -Dm 644 "$DIR/wireplumber/$WP_FILE.lua" ~/.config/wireplumber/bluetooth.lua.d/$WP_FILE.lua
    else
        say "WirePlumber $WP_VER -> .conf ayarı kuruluyor ($WP_FILE)"
        install -Dm 644 "$DIR/wireplumber/$WP_FILE.conf" ~/.config/wireplumber/wireplumber.conf.d/$WP_FILE.conf
    fi

    # 2b) AAC eklentisi; derlenemezse kurulum durmaz, kulaklık SBC ile çalışır
    if [ -n "$DO_AAC" ]; then
        bash "$DIR/bin/build-aac-plugin.sh" && AAC_BUILT=1 || \
            warn "AAC eklentisi kurulamadı, SBC ile devam (sonra tekrar: $DIR/bin/build-aac-plugin.sh)"
    fi

    # 3) Oturum açılışında otomatik bağlanma servisi (eski adıyla kuruluysa kaldırılır, ikisi birden çalışmasın)
    if [ -f ~/.config/systemd/user/arctis-autoconnect.service ]; then
        systemctl --user disable --now arctis-autoconnect.service || true
        rm -f ~/.config/systemd/user/arctis-autoconnect.service ~/.local/bin/arctis-autoconnect.sh
    fi
    say "Otomatik bağlanma servisi kuruluyor"
    install -Dm 755 "$DIR/systemd/kulaklik-autoconnect.sh" ~/.local/bin/kulaklik-autoconnect.sh
    install -Dm 644 "$DIR/systemd/kulaklik-autoconnect.service" ~/.config/systemd/user/kulaklik-autoconnect.service
    systemctl --user daemon-reload
    systemctl --user enable kulaklik-autoconnect.service
fi

# 4) EasyEffects presetleri + kulaklık bağlanınca otomatik yükleme
if flatpak info com.github.wwmm.easyeffects >/dev/null 2>&1; then
    EE_DIR=~/.var/app/com.github.wwmm.easyeffects/config/easyeffects
    # EasyEffects 8+ presetleri config değil data klasöründe arar
    if flatpak info com.github.wwmm.easyeffects | grep -qE 'Version: *([89]|[1-9][0-9])\.'; then
        EE8=1
        EE_DIR=~/.var/app/com.github.wwmm.easyeffects/data/easyeffects
        EE_RC=~/.var/app/com.github.wwmm.easyeffects/config/easyeffects/db/easyeffectsrc
        [ -f "$EE_RC" ] || EE_RC=""
    fi
elif command -v easyeffects >/dev/null; then
    EE_DIR=~/.config/easyeffects
    # EasyEffects 8+ GSettings kullanmıyor, presetleri ~/.local/share altında arıyor
    if ! gsettings list-schemas | grep -qx com.github.wwmm.easyeffects; then
        EE8=1
        EE_DIR=~/.local/share/easyeffects
        EE_RC=~/.config/easyeffects/db/easyeffectsrc
    fi
fi
# EasyEffects 8'de --gapplication-service PipeWire'a bağlanmadan asılı kalıyor; arka planda -w ile başlar
[ -n "$EE8" ] && EE_FLAG=-w || EE_FLAG=--gapplication-service
[ -n "$DO_EE" ] || { EE_DIR=""; EE_RC=""; }

if [ -n "$EE_DIR" ]; then
    # Her kulaklığın kendi preset seti var (aynı tür adları, farklı düzeltme). Bağlı kulaklığınki, yoksa eşleşmiş
    # olanınki, o da yoksa Arctis'inki EasyEffects'e kopyalanır; kulaklık değişince Spotify servisi seti değiştirir.
    HEADPHONE="Arctis Nova 3P"
    for filter in Paired Connected; do
        for d in "$DIR"/easyeffects/output/*/; do
            d=$(basename "$d")
            bluetoothctl devices $filter 2>/dev/null | grep -qiF "$d" && HEADPHONE="$d"
        done
    done
    say "EasyEffects presetleri kuruluyor ($HEADPHONE): Genel + $(ls "$DIR/easyeffects/output/$HEADPHONE"/*.json | grep -vc '/Genel.json$') tür"
    mkdir -p "$EE_DIR/output" "$EE_DIR/autoload/output"
    cp "$DIR/easyeffects/output/$HEADPHONE"/*.json "$EE_DIR/output/"
    rm -rf ~/.local/share/spotify-genre-preset/kulakliklar
    mkdir -p ~/.local/share/spotify-genre-preset ~/.local/state/spotify-genre-preset
    cp -r "$DIR/easyeffects/output" ~/.local/share/spotify-genre-preset/kulakliklar
    printf '%s' "$HEADPHONE" > ~/.local/state/spotify-genre-preset/kulaklik
    install -Dm 644 "$DIR/genres.json" ~/.local/share/spotify-genre-preset/genres.json  # menü, kısayollar ve servis okur

    # Bu reponun eski sürümündeki presetler silinmez, kenara alınır; 100 türlük sürümden ana türlere
    # katılanların adları genres.json "merged"da
    mapfile -t MERGED < <(python3 -c 'import json, sys; print("\n".join(json.load(open(sys.argv[1]))["merged"]))' \
                          "$DIR/genres.json")
    MOVED=0
    for p in "${LEGACY_PRESETS[@]}" "${MERGED[@]}"; do
        if [ -f "$EE_DIR/output/$p.json" ]; then
            mkdir -p "$EE_DIR/eski-presetler"
            mv "$EE_DIR/output/$p.json" "$EE_DIR/eski-presetler/"
            MOVED=$((MOVED + 1))
        fi
    done
    [ "$MOVED" -gt 0 ] && say "$MOVED eski preset kenara alındı: $EE_DIR/eski-presetler/"

    MAC=$(bluetoothctl devices 2>/dev/null | grep -iF "$HEADPHONE" | awk '{print $2}' | head -1)
    if [ -n "$DO_GENRE" ]; then  # preseti şarkı seçiyor; kulaklık kopup bağlanınca Genel'e dönmesin
        rm -f "$EE_DIR"/autoload/output/bluez_output.*:headphone-output.json
        say "Kulaklık bağlanınca preset değişmeyecek: çalan şarkının preseti kalır"
    elif [ -n "$MAC" ]; then
        NODE="bluez_output.${MAC//:/_}.1"
        cat > "$EE_DIR/autoload/output/$NODE:headphone-output.json" <<EOF
{
    "device": "$NODE",
    "device-description": "$HEADPHONE",
    "device-profile": "headphone-output",
    "preset-name": "$PRESET"
}
EOF
        say "Kulaklık bağlanınca '$PRESET' otomatik yüklenecek"
    else
        warn "Kulaklık henüz eşleştirilmemiş: eşleştirdikten sonra scripti tekrar çalıştır (otomatik preset için)"
    fi

    # Oturum açılınca arka planda başlasın; pencere kapatılınca efektler kapanmasın
    if [[ "$EE_DIR" != "$HOME"/.var/* ]]; then
        mkdir -p ~/.config/autostart
        sed "s/--gapplication-service/$EE_FLAG/" "$DIR/easyeffects/autostart/easyeffects-service.desktop" \
            > ~/.config/autostart/easyeffects-service.desktop
        gsettings set com.github.wwmm.easyeffects shutdown-on-window-close false 2>/dev/null || true
        gsettings set com.github.wwmm.easyeffects last-used-output-preset "$PRESET" 2>/dev/null || true
    fi

    # 5) Hızlı preset geçişi: Ctrl+Alt+1..7 = üst bar menüsünün satırları, Ctrl+Alt+0 = sıradaki
    install -Dm 755 "$DIR/bin/ee-preset" ~/.local/bin/ee-preset
    say "Klavye kısayolları ekleniyor"
    KB=org.gnome.settings-daemon.plugins.media-keys
    KB_PATH=/org/gnome/settings-daemon/plugins/media-keys/custom-keybindings
    add_shortcut() {  # id, isim, komut, tuş
        local path="$KB_PATH/$1/"
        gsettings set "$KB.custom-keybinding:$path" name "$2"
        gsettings set "$KB.custom-keybinding:$path" command "$3"
        gsettings set "$KB.custom-keybinding:$path" binding "$4"
        gsettings set $KB custom-keybindings "$(gsettings get $KB custom-keybindings | python3 -c "
import ast,sys; l=ast.literal_eval(sys.stdin.read().replace('@as ','')); '$path' in l or l.append('$path'); print(l)")"
    }
    for i in 1 2 3 4 5 6 7; do
        add_shortcut "ee-preset-$i" "EasyEffects: menüdeki $i. satır" "$HOME/.local/bin/ee-preset $i" "<Control><Alt>$i"
    done
    add_shortcut "ee-preset-next" "EasyEffects: sıradaki preset" \
        "$HOME/.local/bin/ee-preset next" "<Control><Alt>0"

    # 5b) Spotify'da çalan şarkının türüne göre otomatik preset
    if [ -n "$DO_GENRE" ]; then
        say "Spotify tür takibi kuruluyor"
        install -Dm 755 "$DIR/bin/spotify-genre-preset" ~/.local/bin/spotify-genre-preset
        install -Dm 644 "$DIR/core/genre_core.py" ~/.local/share/spotify-genre-preset/genre_core.py  # tür mantığı (Windows/macOS ile ortak)
        install -Dm 644 "$DIR/systemd/spotify-genre-preset.service" ~/.config/systemd/user/spotify-genre-preset.service
        rm -f ~/.cache/spotify-genre-preset.json   # tür eşlemesi değişmiş olabilir, baştan sorulsun
        python3 - "$MODE" ~/.config/spotify-genre-preset/config.json ~/.local/share/spotify-genre-preset/genres.json \
            ~/.local/state/spotify-genre-preset/kilit <<'PY'
import json, os, sys
mode, path, genres, lock = sys.argv[1:5]
cat = json.load(open(genres))
old = json.load(open(path)) if os.path.exists(path) else {}
sabit = old.pop("sabit", None) or []  # kaldırılan "Sabit 5 tür" modunun listesi; diğer modlarda kullanılmıyordu
sabitle = []
for name in old.get("sabitle", sabit if old.get("mode") == "sabit" else []):  # 100 türlük sürümün adları ana türe
    name = cat["merged"].get(name, name)
    if name not in sabitle:
        sabitle.append(name)
os.makedirs(os.path.dirname(path), exist_ok=True)
json.dump({**old, "mode": mode, "sabitle": sabitle}, open(path, "w"), ensure_ascii=False, indent=1)  # gizli vb. korunur
if os.path.exists(lock):  # kilitli preset de
    name = open(lock).read().strip()
    if name in cat["merged"]:
        open(lock, "w").write(cat["merged"][name])
PY
        if [ "$MODE" = hesap ] && [ ! -f ~/.config/spotify-genre-preset/spotify.json ] && [ -t 0 ]; then
            say "Spotify hesabını bağlama (README: Spotify hesabını bağlama)"
            ~/.local/bin/spotify-genre-preset --login || warn "Giriş yapılmadı; sonra: spotify-genre-preset --login"
        fi
        systemctl --user daemon-reload
        systemctl --user enable spotify-genre-preset.service
        systemctl --user restart spotify-genre-preset.service
    elif [ -f ~/.config/systemd/user/spotify-genre-preset.service ]; then
        say "Spotify tür takibi kaldırılıyor"
        systemctl --user disable --now spotify-genre-preset.service
        rm -f ~/.config/systemd/user/spotify-genre-preset.service ~/.local/bin/spotify-genre-preset
    fi
elif [ -n "$DO_EE" ]; then
    warn "EasyEffects kurulu değil, presetler atlandı"
fi

# 6) GNOME uzantıları: Dynamic Music Pill (üst barda şarkı kontrolü) ve
#    EasyEffects Preset Selector (üst barda preset menüsü)
install_extension() {  # uuid
    local uuid="$1" url tmp ver
    [ -d ~/.local/share/gnome-shell/extensions/"$uuid" ] && return 0
    ver=$(gnome-shell --version | grep -oE '[0-9]+' | head -1)
    url=$(curl -fsSL "https://extensions.gnome.org/extension-info/?uuid=$uuid&shell_version=$ver" \
          | python3 -c 'import json,sys; print(json.load(sys.stdin)["download_url"])' 2>/dev/null) || url=""
    if [ -z "$url" ]; then
        warn "$uuid bu GNOME sürümü ($ver) için bulunamadı, atlandı"
        return 1
    fi
    tmp=$(mktemp -d)
    curl -fsSL -o "$tmp/ext.zip" "https://extensions.gnome.org$url"
    gnome-extensions install --force "$tmp/ext.zip"
    rm -rf "$tmp"
}
disable_extension() {  # uuid
    gsettings set org.gnome.shell enabled-extensions \
        "$(gsettings get org.gnome.shell enabled-extensions | python3 -c "
import ast,sys; l=ast.literal_eval(sys.stdin.read().replace('@as ','')); print([e for e in l if e != '$1'])")"
}
enable_extension() {  # uuid -- yeni kurulan uzantı GNOME yeniden yüklenmeden görünmez,
                      # listeye ekleyip bir sonraki oturumda açılmasını garantile
    gnome-extensions enable "$1" 2>/dev/null || \
        gsettings set org.gnome.shell enabled-extensions \
            "$(gsettings get org.gnome.shell enabled-extensions | python3 -c "
import ast,sys; l=ast.literal_eval(sys.stdin.read().replace('@as ','')); '$1' in l or l.append('$1'); print(l)")"
}

if command -v gnome-shell >/dev/null; then
    PILL="dynamic-music-pill@andbal"
    if [ -n "$DO_PILL" ]; then
        say "Dynamic Music Pill kuruluyor"
        if install_extension "$PILL"; then
            dconf load /org/gnome/shell/extensions/dynamic-music-pill/ < "$DIR/gnome/dynamic-music-pill.ini"
            enable_extension "$PILL"
        fi
    fi
    if [ -n "$EE_DIR" ]; then
        SELECTOR="eepresetselector@ulville.github.io"
        MENU="genre-eq-menu@muhammetaliyoldar"
        OLD_MENU="arctis-preset-menu@muhammetaliyoldar"  # menünün eski adı, kaldırılır
        EXT_DIR=~/.local/share/gnome-shell/extensions
        [ -d "$EXT_DIR/$OLD_MENU" ] && { disable_extension "$OLD_MENU"; rm -rf "${EXT_DIR:?}/$OLD_MENU"; }
        if [ -n "$DO_GENRE" ]; then
            # Kendi menümüz (kilit + en çok dinlenen 5 + Genel) tüm presetleri listeleyen Selector'ın yerine geçer
            say "Preset menüsü kuruluyor (kilit + en çok dinlenen 5 preset + Genel)"
            mkdir -p "$EXT_DIR" && rm -rf "$EXT_DIR/$MENU" && cp -r "$DIR/gnome/$MENU" "$EXT_DIR/"
            enable_extension "$MENU"
            disable_extension "$SELECTOR"
        else
            [ -d "$EXT_DIR/$MENU" ] && { disable_extension "$MENU"; rm -rf "${EXT_DIR:?}/$MENU"; }
            say "EasyEffects Preset Selector kuruluyor"
            install_extension "$SELECTOR" && enable_extension "$SELECTOR"
        fi
    fi
fi

# 7) Ayarları uygula. EasyEffects açıkken WirePlumber yeniden başlarsa ses bağlantıları kopuyor, EasyEffects 8 de
#    kapanırken ayar dosyasını yeniden yazıyor; o yüzden EasyEffects kapatılır, ayarlar yazılır, sonra yeniden açılır.
if { [ -n "$DO_BT" ] || [ -n "$EE_RC" ]; } && pgrep -x easyeffects >/dev/null; then
    EE_RESTART=1
    easyeffects -q || true
    for _ in $(seq 1 10); do pgrep -x easyeffects >/dev/null || break; sleep 0.5; done
fi
if [ -n "$EE_RC" ]; then
    # processAllInputs açıkken her kayıt akışı EasyEffects'in sanal mikrofonuna taşınıyor, Meet kulaklık mikrofonunu
    # kullanamıyor. Giriş cihazı Bluetooth olmayan ilk mikrofona sabitlenir; yoksa EasyEffects Bluetooth mikrofonunu
    # açık tutuyor ve kulaklık telefon kalitesinde (HFP) kalıyor.
    MIC=$(pw-dump 2>/dev/null | python3 -c '
import json, sys
for o in json.load(sys.stdin):
    p = (o.get("info") or {}).get("props") or {}
    if p.get("media.class") == "Audio/Source" and p.get("device.api") == "alsa":
        print(p["node.name"])
        break' 2>/dev/null) || MIC=""
    say "EasyEffects 8 ayarları: kayıt akışları işlenmiyor${MIC:+, giriş cihazı $MIC}"
    python3 - "$EE_RC" "$MIC" <<'PY'
import os, sys
path, mic = sys.argv[1:3]
want = {"EffectsPipelines": {"processAllInputs": "false"}}
if mic:
    want["StreamInputs"] = {"useDefaultInputDevice": "false", "inputDevice": mic}
lines = open(path).read().splitlines() if os.path.exists(path) else []
for group, keys in want.items():  # KConfig: [Grup] ve altında anahtar=değer; diğer grup ve anahtarlar korunur
    head = f"[{group}]"
    if head not in lines:
        lines += ["", head] if lines else [head]
    start = lines.index(head) + 1
    end = next((i for i in range(start, len(lines)) if lines[i].startswith("[")), len(lines))
    for key, value in keys.items():
        i = next((i for i in range(start, end) if lines[i].split("=", 1)[0].strip() == key), None)
        if i is None:
            lines.insert(start, f"{key}={value}")
            end += 1
        else:
            lines[i] = f"{key}={value}"
os.makedirs(os.path.dirname(path), exist_ok=True)
open(path, "w").write("\n".join(lines) + "\n")
PY
fi
if [ -n "$DO_BT" ]; then
    if [ -n "$AAC_BUILT" ]; then
        say "PipeWire ve WirePlumber yeniden başlatılıyor (AAC eklentisi için; ses birkaç saniye kopabilir)"
        systemctl --user restart pipewire wireplumber
    else
        say "WirePlumber yeniden başlatılıyor (kulaklık birkaç saniye kopabilir)"
        systemctl --user restart wireplumber
    fi
    systemctl --user start kulaklik-autoconnect.service --no-block
fi
if [ -n "$EE_RESTART" ]; then
    sleep 3
    setsid -f easyeffects "$EE_FLAG" >/dev/null 2>&1
fi

echo
say "Kurulum tamam."
[ -n "$EE_DIR" ] && echo "    Preset geçişi: Ctrl+Alt+1..7 üst bar menüsündeki satırlar | Ctrl+Alt+0 sıradaki"
[ -n "$EE_DIR" ] && [ -n "$DO_GENRE" ] && echo "    Spotify tür takibini izlemek için: journalctl --user -u spotify-genre-preset -f"
[ -n "$EE_DIR" ] && [ "$MODE" = hesap ] && [ ! -f ~/.config/spotify-genre-preset/spotify.json ] && \
    echo "    Spotify hesabı bağlı değil: spotify-genre-preset --login (README: Spotify hesabını bağlama)"
[ -n "$DO_PILL$EE_DIR" ] && echo "    Üst bardaki uzantılar görünmezse oturumu kapatıp aç."
[ -n "$AAC_BUILT" ] && echo "    AAC için kulaklığın bağlantısını kesip yeniden bağla ve Spotify'ı kapatıp aç."
[ -n "$NEED_REBOOT" ] && warn "WiFi sürücü ayarlarının devreye girmesi için bilgisayarı yeniden başlat."
exit 0
