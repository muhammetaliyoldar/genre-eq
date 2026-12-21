#!/bin/bash
# Oturum açıldıktan sonra ilk 2 dakika eşleşmiş kulaklıklara (Arctis Nova 3P, FreeBuds Pro 5) bağlanmayı dener.
# Kulaklık açılışta zaten açıksa ve kendisi bağlanmadıysa bağlantıyı bilgisayar kurar; biri bağlanınca durur.
mapfile -t MACS < <(bluetoothctl devices | grep -iE 'Arctis Nova 3P|FreeBuds Pro 5' | awk '{print $2}')
[ ${#MACS[@]} -eq 0 ] && exit 0
for _ in $(seq 1 12); do
    for MAC in "${MACS[@]}"; do
        bluetoothctl info "$MAC" | grep -q "Connected: yes" && exit 0
        bluetoothctl connect "$MAC" >/dev/null 2>&1
        bluetoothctl info "$MAC" | grep -q "Connected: yes" && exit 0
    done
    sleep 10
done
