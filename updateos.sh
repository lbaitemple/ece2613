#!/usr/bin/env bash
# Configure ECE2612/ECE2613 FPGA tools and editor settings.
# With --prepare-student, also perform the original fresh-image lab cleanup.
set -euo pipefail
WORKSPACE=/home/ubuntu/environment/ece2613
BACKDOOR=/home/ubuntu/backdoor
QUARTUS=/home/ubuntu/intelFPGA_lite/23.1std/quartus
MODELSIM=/home/ubuntu/intelFPGA/20.1/modelsim_ase

[[ $(id -un) == ubuntu && $HOME == /home/ubuntu ]] || { echo 'Run as the ubuntu user.' >&2; exit 1; }
[[ $# -le 1 && ( $# -eq 0 || ${1:-} == --prepare-student ) ]] || { echo 'Usage: bash updateos.sh [--prepare-student]' >&2; exit 1; }
cd "$WORKSPACE"
[[ -f settings.json ]] || { echo 'Missing workspace settings.json.' >&2; exit 1; }
[[ -f "$BACKDOOR/ms_simulate" && -f "$BACKDOOR/q_synthesize" ]] || {
    echo "Missing FPGA helpers in $BACKDOOR; run setup.bash or migrate the existing helper directory first." >&2; exit 1;
}

# Fix known tool-root definitions in release helpers; handle both spellings.
for helper in ms_simulate q_synthesize qs_synthesize simulate synthesize; do
    file="$BACKDOOR/$helper"
    [[ -f "$file" ]] || continue
    sed -i \
        -e 's|^export MODELSIM_ROOTDIR=.*$|export MODELSIM_ROOTDIR=/home/ubuntu/intelFPGA/20.1/modelsim_ase|' \
        -e 's|^export QUARTUS_ROOTDIR=.*$|export QUARTUS_ROOTDIR=/home/ubuntu/intelFPGA_lite/23.1std/quartus|' \
        -e 's|/home/ubuntu/environment/ece2613/backdoor|/home/ubuntu/backdoor|g' \
        -e 's|/home/ubuntu/environment/backdoor|/home/ubuntu/backdoor|g' \
        -e 's|\${ECE2612}/backdoor|/home/ubuntu/backdoor|g' \
        -e 's|\$ECE2612/backdoor|/home/ubuntu/backdoor|g' "$file"
    chmod u+x "$file"
done

mkdir -p "$HOME/.config/ece2612"
cat > "$HOME/.config/ece2612/env.sh" <<'ENV'
export ECE2612=/home/ubuntu/environment/ece2613
export BACKDOOR=/home/ubuntu/backdoor
export QUARTUS_ROOTDIR=/home/ubuntu/intelFPGA_lite/23.1std/quartus
export MODELSIM_ROOTDIR=/home/ubuntu/intelFPGA/20.1/modelsim_ase
# Keep the tool PATH idempotent when both login and interactive shells source it.
for _ece_dir in "$ECE2612/bin" "$BACKDOOR" "$MODELSIM_ROOTDIR/bin" "$QUARTUS_ROOTDIR/bin"; do
    case ":$PATH:" in
        *":$_ece_dir:"*) ;;
        *) PATH="$_ece_dir:$PATH" ;;
    esac
done
unset _ece_dir
export PATH
umask 027

pof2svf() {
    local file_base_name="${1:-}"
    if [[ -z "$file_base_name" ]]; then
        echo 'Usage: pof2svf <file_base_name>'
        return 1
    fi
    "$QUARTUS_ROOTDIR/bin/quartus_cpf" -c -q 1MHz -g 3.3 -n p \
        "output_files/${file_base_name}.pof" "output_files/${file_base_name}.p.svf"
}
ENV
# Preserve user startup files. Source after any existing legacy assignments.
LINE='[ -f "$HOME/.config/ece2612/env.sh" ] && . "$HOME/.config/ece2612/env.sh"'
for file in "$HOME/.bashrc" "$HOME/.bash_profile"; do
    if [[ "$file" == "$HOME/.bash_profile" && ! -e "$file" ]]; then
        # Bash prefers .bash_profile over .profile; retain Ubuntu's normal login setup.
        printf '%s\n' '[ -f "$HOME/.profile" ] && . "$HOME/.profile"' > "$file"
    fi
    touch "$file"
    grep -Fxq "$LINE" "$file" || printf '\n%s\n' "$LINE" >> "$file"
done

# Fresh lab defaults in both editor locations. Back up old settings before replacing.
for dir in "$HOME/.vscode-server/data/Machine" "$HOME/.local/share/code-server/User"; do
    mkdir -p "$dir"
    if [[ -f "$dir/settings.json" ]] && ! cmp -s settings.json "$dir/settings.json"; then
        cp -p "$dir/settings.json" "$dir/settings.json.ece2612-backup.$(date +%Y%m%d-%H%M%S)"
    fi
    cp settings.json "$dir/settings.json"
done

if [[ ${1:-} == --prepare-student ]]; then
    # Copy Intel lab additions before cleaning the original teaching distribution.
    [[ -d intel_extra_files_2020f ]] || { echo 'Missing Intel lab additions; refusing fresh cleanup.' >&2; exit 1; }
    for lab in lab1 lab2 lab3 lab4 lab5 lab5a lab6 lab6a lab7a lab7c lab8 lego/lab17 lego/lab18 lego/lab19; do
        [[ -d "$lab" && -d "intel_extra_files_2020f/$lab" ]] || { echo "Missing lab: $lab" >&2; exit 1; }
        cp "intel_extra_files_2020f/$lab/"* "$lab/"
    done
    # Preserve aws2's fresh student distribution behavior; never delete ~/.git.
    rm -rf -- .git intel_extra_files_2020f handsfree imgs aux wireless scripts
    rm -f -- ./*.xdc ./*.tcl ./*.bash ./*sh
    find . -type d -name 'lab[0-9]*' -print0 |
        while IFS= read -r -d '' lab_dir; do
            find "$lab_dir" -type f \( -name '*.sim' -o -name '*.xdc' -o \
                -name '*top_io_wrapper.*' -o -name 'hf*' \) -print -delete
        done
fi
printf 'Configured ECE2612=%s and BACKDOOR=%s\n' "$WORKSPACE" "$BACKDOOR"
