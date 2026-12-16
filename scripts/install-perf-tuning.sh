#!/usr/bin/env bash
# Install performance tuning that isn't covered by the oomd/zram setup:
#   - VM sysctls tuned for the zram-primary swap layout (see the conf for why)
#   - more inotify watches for dev file watchers (localsearch caps it at 65536)
#   - disable NetworkManager-wait-online, which blocks boot ~5s waiting for the
#     network to be fully up (nothing in a Sway desktop needs that gate)
#
# Symlinks the sysctl drop-ins into /etc so a reinstall just re-runs this.
# Companion to scripts/install-oomd-tuning.sh.
set -euo pipefail

DOTFILES="${DOTFILES:-$HOME/dotfiles}"

SYSCTL_CONFS=(99-vm-tuning.conf 90-inotify.conf)

for f in "${SYSCTL_CONFS[@]}"; do
  [[ -f "$DOTFILES/etc/sysctl.d/$f" ]] || { echo "missing: $DOTFILES/etc/sysctl.d/$f" >&2; exit 1; }
done

# --- sysctls -----------------------------------------------------------------
# ln -sfn also replaces a plain file left by a hand-written `tee`.
sudo mkdir -p /etc/sysctl.d
for f in "${SYSCTL_CONFS[@]}"; do
  sudo ln -sfn "$DOTFILES/etc/sysctl.d/$f" "/etc/sysctl.d/$f"
done
sudo sysctl --system >/dev/null

# --- Boot: don't block on network-online -------------------------------------
# Idempotent: disabling an already-disabled unit is a no-op that exits 0.
sudo systemctl disable NetworkManager-wait-online.service >/dev/null 2>&1 || true

echo
echo "== effective sysctls =="
for k in vm.page-cluster vm.swappiness vm.vfs_cache_pressure vm.watermark_scale_factor \
         fs.inotify.max_user_watches; do
  printf "  %-28s = %s\n" "$k" "$(sysctl -n "$k")"
done
echo
echo "== NetworkManager-wait-online (expect: disabled) =="
systemctl is-enabled NetworkManager-wait-online.service 2>&1 | sed 's/^/  /'
echo
echo "Boot change takes effect next reboot; sysctls are live now."
