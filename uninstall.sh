#!/bin/bash
# install.sh ile kurulan her şeyi kaldırır (EasyEffects presetleri hariç).

for s in kulaklik-autoconnect arctis-autoconnect; do systemctl --user disable --now $s.service 2>/dev/null; done  # yeni ve eski adı
systemctl --user disable --now spotify-genre-preset.service 2>/dev/null
rm -f ~/.config/systemd/user/{kulaklik,arctis}-autoconnect.service ~/.local/bin/{kulaklik,arctis}-autoconnect.sh \
      ~/.config/systemd/user/spotify-genre-preset.service ~/.local/bin/spotify-genre-preset \
      ~/.cache/spotify-genre-preset.json ~/.local/state/spotify-genre-preset/{kilit,kulaklik}
rm -rf ~/.local/share/spotify-genre-preset
systemctl --user daemon-reload

rm -f ~/.config/wireplumber/bluetooth.lua.d/51-arctis-{a2dp,sbc}-only.lua \
      ~/.config/wireplumber/wireplumber.conf.d/51-arctis-{a2dp,sbc}-only.conf
rm -f ~/.config/easyeffects/autoload/output/bluez_output.*:headphone-output.json \
      ~/.local/share/easyeffects/autoload/output/bluez_output.*:headphone-output.json \
      ~/.var/app/com.github.wwmm.easyeffects/{config,data}/easyeffects/autoload/output/bluez_output.*:headphone-output.json

if [ -f /etc/modprobe.d/rtw88.conf ] || [ -f /etc/modprobe.d/rtw89.conf ] || \
   [ -f /etc/NetworkManager/conf.d/wifi-powersave-off.conf ]; then
    sudo rm -f /etc/modprobe.d/rtw88.conf /etc/modprobe.d/rtw89.conf /etc/NetworkManager/conf.d/wifi-powersave-off.conf \
        && echo "rtw88/rtw89 ve WiFi güç tasarrufu ayarları kaldırıldı (yeniden başlatınca geçerli)"
fi
# /etc/modprobe.d/btusb.conf bilerek bırakılıyor: Bluetooth adaptörünün uykuya
# geçmemesi her durumda zararsız ve çoğu sistemde zaten istenen ayar.

# Preset menüsü (Spotify tür takibiyle geliyor); yerine Preset Selector geri açılır.
# Dinleme sayıları ve geçmişi (~/.local/state/spotify-genre-preset/state.json, gecmis.json) bilerek bırakılıyor.
for MENU in genre-eq-menu@muhammetaliyoldar arctis-preset-menu@muhammetaliyoldar; do  # yeni ve eski adı
    gsettings set org.gnome.shell enabled-extensions "$(gsettings get org.gnome.shell enabled-extensions | python3 -c "
import ast,sys; l=ast.literal_eval(sys.stdin.read().replace('@as ','')); print([e for e in l if e != '$MENU'])")"
    rm -rf ~/.local/share/gnome-shell/extensions/$MENU
done
gnome-extensions enable eepresetselector@ulville.github.io 2>/dev/null

# Preset kısayolları
rm -f ~/.local/bin/ee-preset
KB=org.gnome.settings-daemon.plugins.media-keys
KB_PATH=/org/gnome/settings-daemon/plugins/media-keys/custom-keybindings
for id in ee-preset-1 ee-preset-2 ee-preset-3 ee-preset-4 ee-preset-5 ee-preset-6 ee-preset-7 ee-preset-next; do
    gsettings reset-recursively "$KB.custom-keybinding:$KB_PATH/$id/" 2>/dev/null
done
gsettings set $KB custom-keybindings "$(gsettings get $KB custom-keybindings | python3 -c "
import ast,sys; l=ast.literal_eval(sys.stdin.read().replace('@as ','')); print([p for p in l if '/ee-preset-' not in p])")"

systemctl --user restart wireplumber
if pgrep -x easyeffects >/dev/null; then
    sleep 3; easyeffects -q; sleep 2
    # EasyEffects 8 (GSettings şeması yok) --gapplication-service ile PipeWire'a bağlanmadan asılı kalıyor
    gsettings list-schemas | grep -qx com.github.wwmm.easyeffects && EE_FLAG=--gapplication-service || EE_FLAG=-w
    setsid -f easyeffects "$EE_FLAG" >/dev/null 2>&1
fi
echo "Kaldırıldı. Presetler EasyEffects'te ve GNOME uzantıları (Music Pill, Preset Selector) yerinde duruyor; istersen Uzantılar uygulamasından kaldırabilirsin."
# AAC eklentisi sistem dosyası ve zararsız, bilerek bırakılıyor
AAC=$(compgen -G '/usr/lib/*/spa-0.2/bluez5/libspa-codec-bluez5-aac.so') && [ -d ~/.local/share/pipewire-aac ] && \
    echo "Derlenen AAC eklentisi bırakıldı; kaldırmak için: sudo rm $AAC; rm -r ~/.local/share/pipewire-aac; systemctl --user restart pipewire wireplumber"
