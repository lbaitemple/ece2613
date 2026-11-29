    printf '%s  %s\n' \
        '3ccbc52ca31acf0e8c915ec903c361f49b5a56ad8e81364f9483a8bda91dee7f' "libncurses5_${LEGACY_VERSION}_i386.deb" \
        '67b85304831409ba28dcdd415af8c0e849b8d0c1ef3d6427c3c81b978d1ee176' "libtinfo5_${LEGACY_VERSION}_i386.deb" \
        | sha256sum -c -
    # Make the staging path traversable by APT's unprivileged download user.
    chmod 755 "$STAGE"
    chmod 644 ./*.deb
    sudo apt-get install -y "./libtinfo5_${LEGACY_VERSION}_i386.deb" \
        "./libncurses5_${LEGACY_VERSION}_i386.deb"
else
    echo "Cannot resolve libncurses5:i386 and libtinfo5:i386 on Ubuntu $OS_VERSION." >&2
    echo 'Check the AMI APT sources and i386 package indexes, or use Ubuntu 22.04 LTS.' >&2
    exit 1
fi

# Fail early if the required compatibility libraries were not installed.
for library in libncurses.so.5 libtinfo.so.5; do
    [[ -e "/usr/lib/i386-linux-gnu/$library" || -e "/lib/i386-linux-gnu/$library" ]] || {
        echo "Missing 32-bit compatibility library: $library" >&2; exit 1;
    }
done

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
