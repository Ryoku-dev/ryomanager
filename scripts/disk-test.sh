#!/bin/bash
# Run the drive tests against image files, with their own UDisks, bus and /etc,
# so no real drive and no system file is ever written. Needs root for the mounts.
set -euo pipefail

if [[ ${1:-} != inside ]]; then
	cd "$(dirname "$(realpath "$0")")/.."
	work=$(mktemp -d)
	make generate
	go test -c -race -o "$work/disk.test" .
	exec sudo unshare --mount --propagation private "$0" inside "$work"
fi

test=$2/disk.test
work=$2/private
mkdir "$work"
mount -t tmpfs -o size=8g tmpfs "$work"
mkdir "$work/up" "$work/work" "$work/images"
mount -t overlay overlay /etc -o "lowerdir=/etc,upperdir=$work/up,workdir=$work/work"
for dir in /mnt /run/media /run/udisks2 /var/lib/udisks2; do
	mkdir -p "$dir"
	mount -t tmpfs tmpfs "$dir"
done

cat >"$work/bus.conf" <<-EOF
	<busconfig>
	  <type>system</type>
	  <listen>unix:path=$work/bus</listen>
	  <auth>EXTERNAL</auth>
	  <policy context="default">
	    <allow user="*"/><allow own="*"/><allow send_type="method_call"/>
	    <allow send_type="signal"/><allow send_type="method_return"/><allow send_type="error"/>
	    <allow receive_type="signal"/><allow receive_type="method_call"/>
	    <allow receive_type="method_return"/><allow receive_type="error"/>
	  </policy>
	</busconfig>
EOF
export DBUS_SYSTEM_BUS_ADDRESS=unix:path=$work/bus
dbus-daemon --config-file="$work/bus.conf" --nofork &
bus=$!
for _ in {1..50}; do [[ -S $work/bus ]] && break || sleep .1; done
/usr/lib/udisks2/udisksd >"$work/udisksd.log" 2>&1 &
daemon=$!
trap 'kill $daemon $bus 2>/dev/null || true' EXIT
sleep 2

status=0
RYOMANAGER_DISK_IMAGES="$work/images" "$test" -test.run 'TestDiskChanges' -test.v || status=$?
[[ $status == 0 ]] || tail -30 "$work/udisksd.log"
exit "$status"
