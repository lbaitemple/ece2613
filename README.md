# ECE2612 / ECE2613 AWS EC2 setup (aws2)

Course instructions: https://sites.google.com/a/temple.edu/ece2612/home/cloud9-setup

The student workspace remains `/home/ubuntu/environment/ece2613`. FPGA helper
scripts live separately in `/home/ubuntu/backdoor`. The `ECE2612` variable
continues to point to the student workspace; `BACKDOOR` points to the helpers.
Quartus 23.1std and ModelSim 20.1 retain their existing installation paths.

## Fresh Ubuntu EC2 instance

Run as `ubuntu` (not root); use sudo for system package operations.
Use the same compatible Ubuntu image as the existing aws2 deployment.

```bash
mkdir -p ~/environment
cd ~/environment
git clone -b aws2 https://github.com/lbaitemple/ece2613.git
cd ece2613
bash setup.bash
```

The `setup.bash` command assumes the updated files have been committed to the
branch. It prepares a fresh student workspace, including the original aws2
lab-copy and cleanup steps (removes installer files and workspace Git metadata).
Do not run it in an existing student's working directory.

## Editor

For VS Code Remote SSH, install Remote - SSH, Code Runner, a SystemVerilog
language extension, and a waveform viewer. In code-server, keep the existing
Code Runner, SystemVerilog and VaporView extensions from your provisioning
configuration. Open `/home/ubuntu/environment/ece2613` as the workspace.
The installer copies Code Runner defaults to the VS Code Remote SSH and
code-server settings locations. Existing settings are backed up if different.

## Test

Open a new terminal and run:

```bash
printf '%s\n' "$ECE2612" "$BACKDOOR"
command -v quartus_sh quartus_cpf vsim ms_simulate q_synthesize
cd "$ECE2612/lab1"
ms_simulate gates
q_synthesize lab1_top
```

Right-click a `.m_sim` or `.qsf` file in the editor and select Run Code.
The `.qsf` Code Runner command also converts the generated SOF and POF files
into SVF and P.SVF files in `output_files/`, as in the original aws2 branch.
The Intel flow is installed here; legacy Vivado `.sim`/`.tcl` mappings are
retained but require a separate compatible Vivado installation.

## Existing student instance (migration without lab cleanup)

Back up student data first and close running simulation/synthesis jobs. Copy
only the updated `settings.json` and `updateos.sh` into the workspace. If
`~/backdoor` does not exist, move the existing helper directory from the
workspace (or the old `~/environment/backdoor` location) to `~/backdoor`:

```bash
# Choose the source that actually exists. Do not merge two existing directories.
if [ ! -e ~/backdoor ]; then
    if [ -d ~/environment/ece2613/backdoor ]; then
        mv ~/environment/ece2613/backdoor ~/backdoor
    elif [ -d ~/environment/backdoor ]; then
        mv ~/environment/backdoor ~/backdoor
    fi
fi
cd ~/environment/ece2613
bash updateos.sh
source ~/.config/ece2612/env.sh
```

Do not pass `--prepare-student` during migration: it removes files as part of
fresh provisioning. If both old and new helper directories exist, inspect and
reconcile them manually before removing anything. Reopen code-server and test.
If custom editor user-data paths or workspace-level overrides are used, check
those settings separately.

## CloudFormation integration

Keep the clone destination and code-server workspace unchanged. If your
external CloudFormation template references an old helper path, change it to
`/home/ubuntu/backdoor`. Run the installation as ubuntu with HOME=/home/ubuntu.
Preserve authentication, HTTPS, Nginx, Athena registration, and extension setup.
The external CloudFormation template is not part of this branch.
