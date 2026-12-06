#!/usr/bin/env bash
# ECE2613 aws2 setup with parallel release downloads.
# ECE_DOWNLOAD_MODE=sequential bash setup.bash  # benchmark sequential downloads
export DEBIAN_FRONTEND=noninteractive

setup_start=$SECONDS
log() { printf '[%s] %s\n' "$(date -Is)" "$*"; }
run_timed() {
    local label="$1" start=$SECONDS rc=0
    shift
    log "[START] $label"
    "$@" || rc=$?
    log "[TIMING] $label: $((SECONDS-start)) seconds (exit=$rc)"
    return "$rc"
}

run_timed 'Install unzip' sudo apt install unzip -y || exit 1

# Install runtime dependencies before downloading multi-gigabyte installers.
# A missing dependency must fail early, not after Quartus has been installed.
sudo dpkg --add-architecture i386 || exit 1
run_timed 'APT update' sudo apt-get -o Acquire::Retries=5 update || exit 1
run_timed 'Install Ubuntu runtime dependencies' sudo apt-get -o Acquire::Retries=5 install -y \
    libc6:i386 libstdc++6:i386 gtkwave lib32z1 \
    libxrender1:i386 libxft2 libxft2:i386 libxtst6:i386 libxi6:i386 || exit 1

# Ubuntu 24.04 removed ncurses ABI 5 from its native repositories.
# ModelSim may require ABI 5; ncurses ABI 6 is not a drop-in replacement.
# Use signed Jammy package metadata in an isolated temporary APT directory.
# Only download the two legacy i386 packages; install local .debs using the
# normal host repositories for dependency resolution.
install_legacy_ncurses() (
    local candidate temp
    local -a opts debs
    candidate=$(apt-cache policy libncurses5:i386 | awk '/Candidate:/ {print $2; exit}')
    if [[ -n "$candidate" && "$candidate" != '(none)' ]]; then
        sudo apt-get -o Acquire::Retries=5 install -y libncurses5:i386 libtinfo5:i386
        return $?
    fi
    if dpkg-query -W -f='${Status}\n' libncurses5:i386 libtinfo5:i386 2>/dev/null | \
        grep -cx 'install ok installed' | grep -qx 2; then
        log 'Legacy i386 ncurses libraries already installed'
        return 0
    fi
    . /etc/os-release
    if [[ "${ID:-}" != ubuntu || "${VERSION_ID:-}" != 24.04 ]]; then
        log 'No native libncurses5 candidate; automatic compatibility fallback supports Ubuntu 24.04 only' >&2
        return 1
    fi
    temp=$(mktemp -d) || return 1
    trap 'sudo rm -rf -- "$temp"' EXIT
    chmod 755 "$temp" || return 1
    mkdir -p "$temp/lists/partial" "$temp/debs" || return 1
    cat > "$temp/jammy.list" <<'EOF'
deb [arch=i386 signed-by=/usr/share/keyrings/ubuntu-archive-keyring.gpg] https://archive.ubuntu.com/ubuntu jammy universe
deb [arch=i386 signed-by=/usr/share/keyrings/ubuntu-archive-keyring.gpg] https://archive.ubuntu.com/ubuntu jammy-updates universe
deb [arch=i386 signed-by=/usr/share/keyrings/ubuntu-archive-keyring.gpg] https://security.ubuntu.com/ubuntu jammy-security universe
EOF
    opts=(
        -o "Dir::Etc::sourcelist=$temp/jammy.list"
        -o 'Dir::Etc::sourceparts=-'
        -o "Dir::State::lists=$temp/lists"
        -o 'Dir::Cache::pkgcache='
        -o 'Dir::Cache::srcpkgcache='
        -o 'Acquire::Retries=5'
    )
    sudo apt-get "${opts[@]}" -o APT::Update::Error-Mode=any update || return 1
    (
        cd "$temp/debs" || exit 1
        apt-get "${opts[@]}" download libtinfo5:i386 libncurses5:i386
    ) || return 1
    debs=("$temp"/debs/libtinfo5_*_i386.deb "$temp"/debs/libncurses5_*_i386.deb)
    [[ -f "${debs[0]}" && -f "${debs[1]}" ]] || return 1
    sudo apt-get install -y "${debs[@]}" || return 1
    log 'Installed legacy ncurses ABI 5 libraries from signed Ubuntu Jammy metadata'
)
run_timed 'Install legacy ModelSim ncurses libraries' install_legacy_ncurses || exit 1


# Keep the four release assets together in the course working directory.
BASE_URL='https://github.com/lbaitemple/ece2613/releases/download/v2.0.0'
files=(
    QuartusLiteSetup-23.1std.0.991-linux.run
    max10-23.1std.0.991.qdz
    ModelSimSetup-20.1.1.720-linux.run
    backdoor.zip
)
# Exact byte counts from the v2.0.0 GitHub release metadata.
sizes=(1951782641 300376601 1490725587 5098)

download_asset() {
    local file="$1" expected="$2" start=$SECONDS actual
    local partial="$file.part"
    log "[DOWNLOAD START] $file"
    if [[ -f "$file" ]] && [[ "$(stat -c %s "$file")" == "$expected" ]]; then
        log "[DOWNLOAD SKIP] $file (expected size already present)"
        return 0
    fi
    if [[ -f "$partial" ]]; then
        actual=$(stat -c %s "$partial") || return 1
        if (( actual > expected )); then
            rm -f -- "$partial" || return 1
        fi
    fi
    # A complete partial file can be promoted without downloading again.
    if [[ ! -f "$partial" ]] || [[ "$(stat -c %s "$partial")" != "$expected" ]]; then
        if ! wget -nv -c --tries=5 --timeout=60 --waitretry=5 \
            -O "$partial" "$BASE_URL/$file"; then
            log "[DOWNLOAD ERROR] $file" >&2
            return 1
        fi
    fi
    actual=$(stat -c %s "$partial") || return 1
    if [[ "$actual" != "$expected" ]]; then
        log "[DOWNLOAD ERROR] $file: expected $expected bytes, got $actual" >&2
        return 1
    fi
    mv -f -- "$partial" "$file" || return 1
    log "[TIMING] Download $file: $((SECONDS-start)) seconds ($actual bytes)"
}

mode=${ECE_DOWNLOAD_MODE:-parallel}
start_downloads=$SECONDS
case "$mode" in
    parallel)
        log 'Downloading release assets concurrently'
        pids=()
        for i in "${!files[@]}"; do
            download_asset "${files[i]}" "${sizes[i]}" &
            pids+=("$!")
        done
        failed=0
        for i in "${!pids[@]}"; do
            if ! wait "${pids[i]}"; then
                log "[DOWNLOAD ERROR] ${files[i]} failed" >&2
                failed=1
            fi
        done
        if (( failed )); then exit 1; fi
        ;;
    sequential)
        log 'Downloading release assets sequentially'
        for i in "${!files[@]}"; do
            download_asset "${files[i]}" "${sizes[i]}" || exit 1
        done
        ;;
    *)
        log 'ECE_DOWNLOAD_MODE must be parallel or sequential' >&2
        exit 2
        ;;
esac
log "[TIMING] All downloads ($mode): $((SECONDS-start_downloads)) seconds"

# Install only after all downloads have completed and passed size checks.
# Preserve sequential FPGA installation and the course configuration.
chmod +x QuartusLiteSetup-23.1std.0.991-linux.run || exit 1
run_timed 'Quartus installation' ./QuartusLiteSetup-23.1std.0.991-linux.run --mode unattended --accept_eula 1 || exit 1
chmod +x ModelSimSetup-20.1.1.720-linux.run || exit 1
run_timed 'ModelSim installation' ./ModelSimSetup-20.1.1.720-linux.run --mode unattended --accept_eula 1 || exit 1

# updateos.sh requires ./backdoor to remain in the course directory.
run_timed 'Extract course tools' unzip -o backdoor.zip || exit 1

# Preserve existing shell configuration and use the actual workspace path.
path_line='export PATH="$PATH:/home/ubuntu/intelFPGA_lite/23.1std/quartus/bin:/home/ubuntu/environment/ece2613/backdoor:/home/ubuntu/backdoor"'
if ! grep -Fxq "$path_line" "$HOME/.bashrc" 2>/dev/null; then
    printf '\n%s\n' "$path_line" >> "$HOME/.bashrc" || exit 1
fi

cp -r .c9 "$HOME/environment" || exit 1
chmod +x updateos.sh || exit 1
# Configure the workspace before copying the patched tools to the home directory.
run_timed 'Course configuration' ./updateos.sh || exit 1

cp -a backdoor /home/ubuntu/ || exit 1

rm -rf backdoor || exit 1

# Remove downloaded installers only after successful setup.
rm -f -- "${files[@]}" || exit 1
# Preserve legacy cleanup for temporary installer files.
rm -rf -- install*.sh nice-dcv-* || exit 1
log "[TIMING] Total setup.bash: $((SECONDS-setup_start)) seconds (exit=0)"
