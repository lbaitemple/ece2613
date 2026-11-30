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
# Preserve the original aws2 installation order and course configuration.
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

sudo dpkg --add-architecture i386 || exit 1
run_timed 'APT update' sudo apt-get update || exit 1
run_timed 'Install first set of dependencies' sudo apt-get install libc6:i386 libncurses5:i386 libstdc++6:i386 gtkwave -y || exit 1
run_timed 'Install second set of dependencies' sudo apt-get install lib32z1 libxrender1:i386 libxft2 libxft2:i386 libxtst6:i386 libxi6:i386 -y || exit 1
cp -r .c9 "$HOME/environment" || exit 1
chmod +x updateos.sh || exit 1
# Configure the workspace before copying the patched tools to the home directory.
run_timed 'Course configuration' ./updateos.sh || exit 1
cp -a backdoor /home/ubuntu/ || exit 1

# Remove downloaded installers only after successful setup.
rm -f -- "${files[@]}" || exit 1
# Preserve legacy cleanup for temporary installer files.
rm -rf -- install*.sh nice-dcv-* || exit 1
log "[TIMING] Total setup.bash: $((SECONDS-setup_start)) seconds (exit=0)"
