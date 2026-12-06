#!/bin/bash
UNIXNU_ROOT=${UNIXNU_ROOT:-$HOME/unixnu}
set -e
export PATH=$UNIXNU_ROOT/venv/bin:$HOME/.local/bin:/usr/bin:$PATH
export UNIXNU_TOOLCHAIN=/opt/unixnu-linux
export UNIXNU_IPSW=$UNIXNU_ROOT/ipsw/iPad_Pro_HFR_17.7.11_21H461.ipsw
export UNIXNU_UEFI=$UNIXNU_ROOT/uefi-dada
export UNIXNU_UNIQUE_CHIP_ID=0x0123556789abcdef
export UNIXNU_KERNELCACHE=$UNIXNU_ROOT/UniXNU/out/ipsw/21H461/kernelcache.decompressed
cd $UNIXNU_ROOT/UniXNU
echo "== kernel $(date -u +%H:%M:%SZ)"
./unixnu kernel -D ../UniXNU-warsaw --target DEBUG
echo "== payload $(date -u +%H:%M:%SZ)"
./unixnu payload -D ../UniXNU-warsaw --trust-cache $UNIXNU_ROOT/out-warsaw-trust.bin --data-ramdisk $UNIXNU_ROOT/data-seed250-gpt70.img
echo "== bootimg $(date -u +%H:%M:%SZ)"
./unixnu bootimg -D ../UniXNU-warsaw --uefi $UNIXNU_ROOT/uefi-dada --target DEBUG --dtb $UNIXNU_ROOT/UniXNU-warsaw/inputs/live-fdt.dtb -o $UNIXNU_ROOT/staging/boot-m5c-diag250.img
echo "== done $(date -u +%H:%M:%SZ)"
