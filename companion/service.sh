#!/system/bin/sh
MODDIR="${0%/*}"
DATA_DIR="/data/adb/bizarre_companion"
CONF="$DATA_DIR/config.env"
PENDING="$DATA_DIR/.pending"

until [ "$(getprop sys.boot_completed)" = "1" ]; do
    sleep 2
done

mkdir -p "$DATA_DIR"

if [ -f "$PENDING" ]; then
    # Previous boot crashed within 45s after applying OC/UV; roll back safely.
    if [ -f "$CONF" ]; then
        sed -i -e 's/^OC=.*/OC=0/' -e 's/^GPU_OC=.*/GPU_OC=0/' -e 's/^DSU_OC=.*/DSU_OC=0/' -e 's/^UV=.*/UV=0/' "$CONF"
    fi
    rm -f "$PENDING"
    sh "$MODDIR/apply.sh" apply
    exit 0
fi

touch "$PENDING"
sh "$MODDIR/apply.sh" apply
sleep 45
rm -f "$PENDING"
