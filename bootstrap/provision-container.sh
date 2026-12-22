#!/bin/sh
# Rootless container runtime for the vincent service account, from packages
# already installed out of the authenticated Debian bundle. Called by
# provision-local.sh on first boot; the offline container CI job runs this
# same script, so first boot and CI exercise one path.
set -eu
service_user=vincent
service_runtime=/run/vincent
install -d -o "$service_user" -g "$service_user" -m 0700 "$service_runtime"
# Allocate one unused range across both files. Never overlap a pre-existing
# subordinate range belonging to another principal.
subordinate_start=$(python3 - <<'PYRANGE'
from pathlib import Path
ranges = []
for name in ('subuid', 'subgid'):
    for line in Path('/etc/' + name).read_text().splitlines():
        owner, start, count = line.split(':')
        ranges.append((int(start), int(start) + int(count)))
start = 100000
while any(start < end and start + 65536 > begin for begin, end in ranges):
    start += 65536
if start + 65536 > 2**32 - 1:
    raise SystemExit('no safe subordinate identity range available')
print(start)
PYRANGE
)
subordinate_end=$((subordinate_start+65535))
if ! grep -q "^${service_user}:" /etc/subuid; then
    usermod --add-subuids "$subordinate_start-$subordinate_end" "$service_user"
fi
if ! grep -q "^${service_user}:" /etc/subgid; then
    usermod --add-subgids "$subordinate_start-$subordinate_end" "$service_user"
fi
systemctl start vincent-container-namespace.service

# Deterministic rootfs from Debian's authenticated static BusyBox package.
# No registry, image download, project credentials or network is required.
# The rootfs is root-owned, so the rootless runtime cannot create its own
# mount points in it: stage every one that `podman run --read-only` needs.
rootfs=/opt/vincent/container-self-test
install -d -o root -g root -m 0755 "$rootfs" "$rootfs/bin" "$rootfs/etc" \
    "$rootfs/dev" "$rootfs/proc" "$rootfs/sys" "$rootfs/run" "$rootfs/tmp" \
    "$rootfs/var" "$rootfs/var/tmp"
install -o root -g root -m 0755 /usr/bin/busybox "$rootfs/bin/busybox"
for name in hosts hostname resolv.conf; do
    install -o root -g root -m 0644 /dev/null "$rootfs/etc/$name"
done
ln -sfn /proc/mounts "$rootfs/etc/mtab"
