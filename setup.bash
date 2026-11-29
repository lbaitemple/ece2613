#!/usr/bin/env bash
# Fresh ECE2612/ECE2613 AWS EC2 installation (run as ubuntu).
set -euo pipefail
export DEBIAN_FRONTEND=noninteractive

WORKSPACE=/home/ubuntu/environment/ece2613
BACKDOOR=/home/ubuntu/backdoor
RELEASE=https://github.com/lbaitemple/ece2613/releases/download/v2.0.0
QUARTUS=/home/ubuntu/intelFPGA_lite/23.1std/quartus
MODELSIM=/home/ubuntu/intelFPGA/20.1/modelsim_ase

[[ $(id -un) == ubuntu && $HOME == /home/ubuntu ]] || {
    echo 'Run as ubuntu: sudo -H -u ubuntu bash /home/ubuntu/environment/ece2613/setup.bash' >&2
    exit 1
}
cd "$WORKSPACE"
[[ -f updateos.sh && -f settings.json ]] || { echo 'Clone aws2 into the workspace first.' >&2; exit 1; }

sudo dpkg --add-architecture i386
sudo apt-get update
sudo apt-get install -y wget unzip libc6:i386 libncurses5:i386 libstdc++6:i386 gtkwave \
    lib32z1 libxrender1:i386 libxft2 libxft2:i386 libxtst6:i386 libxi6:i386

# Keep downloads out of the student workspace; MAX10 QDZ must be beside the installer.
STAGE=$(mktemp -d)
trap 'rm -rf -- "$STAGE"' EXIT
cd "$STAGE"
if [[ ! -x "$QUARTUS/bin/quartus_sh" ]]; then
    wget -O QuartusLiteSetup-23.1std.0.991-linux.run "$RELEASE/QuartusLiteSetup-23.1std.0.991-linux.run"
    wget -O max10-23.1std.0.991.qdz "$RELEASE/max10-23.1std.0.991.qdz"
    chmod +x QuartusLiteSetup-23.1std.0.991-linux.run
    ./QuartusLiteSetup-23.1std.0.991-linux.run --mode unattended --accept_eula 1
fi
if [[ ! -x "$MODELSIM/bin/vsim" ]]; then
    wget -O ModelSimSetup-20.1.1.720-linux.run "$RELEASE/ModelSimSetup-20.1.1.720-linux.run"
    chmod +x ModelSimSetup-20.1.1.720-linux.run
    ./ModelSimSetup-20.1.1.720-linux.run --mode unattended --accept_eula 1
fi
[[ -x "$QUARTUS/bin/quartus_sh" && -x "$QUARTUS/bin/quartus_cpf" && -x "$MODELSIM/bin/vsim" ]] || {
    echo 'FPGA tool installation did not produce the expected binaries.' >&2; exit 1;
}

# Support archives with a top-level backdoor/ directory or flat contents.
wget -O backdoor.zip "$RELEASE/backdoor.zip"
mkdir extracted
unzip -q backdoor.zip -d extracted
SRC="$STAGE/extracted"
[[ ! -d "$SRC/backdoor" ]] || SRC="$SRC/backdoor"
[[ -f "$SRC/ms_simulate" && -f "$SRC/q_synthesize" ]] || {
    echo 'Unexpected backdoor.zip layout or missing ms_simulate/q_synthesize:' >&2
    find "$STAGE/extracted" -maxdepth 3 -type f -print >&2
    exit 1
}
mkdir -p "$BACKDOOR"
cp -a "$SRC/." "$BACKDOOR/"

cd "$WORKSPACE"
# Existing legacy Cloud9 config is kept for compatibility.
if [[ -d .c9 ]]; then cp -r .c9 /home/ubuntu/environment/; fi
# Original aws2 student lab preparation, only on fresh provisioning.
bash "$WORKSPACE/updateos.sh" --prepare-student
printf '\nInstallation complete. Workspace: %s\nFPGA helpers: %s\n' "$WORKSPACE" "$BACKDOOR"
