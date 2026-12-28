# Build the two-node lab

[← README](../README.md) · [Researcher usage](usage.md)

This is a **fresh-build guide**, not a script to rerun over the working cluster. Follow the host labels. Stop at failed checkpoints. Adapt package names, node resources, and networking to the selected release.

The original environment used Fedora 43 ARM64 and locally built Slurm 26.11.1 RPMs. Exact RPM artifacts and a complete provisioning log were not supplied. Repository packages below offer a simpler compatible rebuild route; they are not a claim to reproduce the original binary versions. The recorded Slurm config is preserved, and missing private/version-specific settings are identified explicitly.

## 1. Prerequisites and VMs

**Host:** Apple Silicon Mac with VMware Fusion, Vagrant, Vagrant VMware provider plugin, and VMware Utility. Allocate at least 4 GiB guest RAM plus enough for the host, two vCPUs per guest, and several tens of GiB of free storage. No GPU is needed.

Install the provider if necessary:

```bash
vagrant plugin install vagrant-vmware-desktop
```

Use the official [VMware provider installation instructions](https://developer.hashicorp.com/vagrant/docs/providers/vmware/installation). The pinned box in [Vagrantfile](../Vagrantfile) is `bento/fedora-latest`, version `202511.16.0`, ARM64. If unavailable, select and record another compatible box rather than silently using a different release. Intel/AMD hosts need an adapted architecture/provider configuration.

**Mac, from the repository root**:

```bash
vagrant validate
vagrant up --provider=vmware_desktop
```

Open two terminals:

```bash
vagrant ssh default
```

```bash
vagrant ssh cn1
```

`default` is the Vagrant name for the Linux host `ctl`. The Vagrantfile disables `/vagrant` syncing because the project explicitly uses NFS.

Checkpoint: `hostname` shows ctl and cn1; `cat /etc/os-release` and `uname -m` show the intended OS/architecture.

## 2. Networking, clocks, and tools

**Both VMs, vagrant**:

```bash
sudo dnf install -y nano python3 nfs-utils chrony firewalld \
  NetworkManager openssh-clients
sudo systemctl enable --now chronyd firewalld
sudo nano /etc/hosts
```

Preserve existing entries and add:

```text
192.168.56.10 ctl
192.168.56.11 cn1
```

Verify on both:

```bash
getent hosts ctl cn1
ip -4 -brief address
ip route
chronyc tracking
```

Ping the other node. Ensure Internet traffic uses the NAT connection rather than an invalid gateway on the private network. If necessary, inspect `nmcli connection show`, then configure the actual private connection:

```bash
sudo nmcli connection modify "PRIVATE_CONNECTION_NAME" \
  ipv4.never-default yes ipv6.never-default yes
```

Apply connection changes using a VM console or a session that will not be disconnected. Connection/interface names vary. Keep SELinux enabled; diagnose denials rather than disabling it.

## 3. Matching Linux identities

Create users before installing packages that may create service accounts. **Both VMs, vagrant**:

```bash
getent passwd munge
getent passwd slurm
getent passwd researcher
getent passwd 1001
getent passwd 1002
getent passwd 2000
getent group 1001
getent group 1002
getent group 2000
```

If names/IDs are unused, on both:

```bash
sudo groupadd --gid 1001 munge
sudo useradd --uid 1001 --gid munge --home-dir /var/lib/munge \
  --shell /sbin/nologin --no-create-home munge
sudo groupadd --gid 1002 slurm
sudo useradd --uid 1002 --gid slurm --home-dir /var/lib/slurm \
  --shell /sbin/nologin --no-create-home slurm
sudo groupadd --gid 2000 researcher
sudo useradd --uid 2000 --gid researcher --create-home \
  --shell /bin/bash researcher
```

If accounts already exist, inspect and reconcile matching IDs before proceeding. Do not blindly renumber package-owned service accounts.

```bash
id munge
id slurm
id researcher
```

On ctl, set a researcher login password:

```bash
sudo passwd researcher
```

Slurm does not need the researcher password on cn1. Use `sudo su - researcher` from vagrant when local switching is needed. Do not add the researcher to sudoers.

## 4. Install Slurm, database, compiler, and containers

Choose one Slurm packaging method, use the same version on both nodes, and record the RPM list.

### Repository package route

Inspect availability first:

```bash
dnf info slurm slurm-slurmctld slurm-slurmd slurm-slurmdbd
```

**ctl, vagrant**:

```bash
sudo dnf install -y munge slurm slurm-slurmctld slurm-slurmdbd mariadb-server
```

**cn1, vagrant**:

```bash
sudo dnf install -y munge slurm slurm-slurmd gcc libgomp apptainer
```

If the selected release does not provide these packages, choose a supported distribution release or build compatible RPMs. Do not mix arbitrary package sets. Package policies, service paths, and Slurm options must match the installed release.

### Local RPM route (original project approach)

Download a selected official Slurm source release from [SchedMD](https://www.schedmd.com/download-slurm/), verify its published integrity information, and build on the same OS/architecture as the target nodes.

Common build requirements include:

```bash
sudo dnf install -y rpm-build rpmdevtools gcc gcc-c++ make autoconf automake \
  munge-devel hwloc-devel dbus-devel libbpf-devel numactl-devel openssl-devel \
  pam-devel readline-devel ncurses-devel perl-devel perl-ExtUtils-MakeMaker
rpmdev-setuptree
```

Install the MariaDB development provider required by the chosen Slurm release (its Fedora name can vary). With an archive supporting the upstream RPM build process:

```bash
rpmbuild -ta /path/to/slurm-VERSION.tar.bz2
find ~/rpmbuild/RPMS -name '*.rpm'
```

Install the relevant base/client/controller/database RPMs on ctl and base/client/compute RPMs on cn1 using `sudo dnf install /path/to/package.rpm`. Build dependency errors identify missing packages; address them rather than bypassing checks. Keep source, checksums, and RPM version records. See the [upstream build guide](https://slurm.schedmd.com/quickstart_admin.html#building-and-installing-slurm) for the selected release.

Checkpoint: `sinfo --version` on ctl, `slurmd -V` on cn1, and `rpm -qa 'slurm*'` agree. Verify `gcc --version` and `apptainer --version` on cn1.

## 5. Munge: one shared authentication key

**ctl, vagrant, fresh cluster only**:

```bash
sudo install -d -o munge -g munge -m 700 /etc/munge
sudo mungekey --create
sudo chown munge:munge /etc/munge/munge.key
sudo chmod 400 /etc/munge/munge.key
sudo restorecon -v /etc/munge/munge.key
sudo install -o vagrant -g vagrant -m 600 \
  /etc/munge/munge.key /home/vagrant/munge.key
```

Transfer through the Mac without committing the key. **Mac, repository root**:

```bash
vagrant ssh-config default > /tmp/mini-hpc-ctl-ssh.conf
vagrant ssh-config cn1 > /tmp/mini-hpc-cn1-ssh.conf
scp -F /tmp/mini-hpc-ctl-ssh.conf default:/home/vagrant/munge.key /tmp/mini-hpc-munge.key
chmod 600 /tmp/mini-hpc-munge.key
scp -F /tmp/mini-hpc-cn1-ssh.conf /tmp/mini-hpc-munge.key cn1:/home/vagrant/munge.key
```

**cn1, vagrant**:

```bash
sudo install -d -o munge -g munge -m 700 /etc/munge
sudo install -o munge -g munge -m 400 \
  /home/vagrant/munge.key /etc/munge/munge.key
sudo restorecon -v /etc/munge/munge.key
rm /home/vagrant/munge.key
```

Remove the temporary copy on ctl and `/tmp/mini-hpc-munge.key` on the Mac after transfer. The SSH configuration files may be reused for source transfer below, then removed.

**Both VMs**:

```bash
sudo systemctl enable --now munge
munge -n | unmunge
```

Verify a freshly generated credential decodes on the other node too, transferring it over SSH if inter-node SSH is configured (`munge -n | ssh cn1 unmunge`, and reverse). Key consistency and synchronized clocks are prerequisites for Slurm communication. Never regenerate only one node's key on an established cluster.

## 6. Accounting on ctl

**ctl, vagrant**:

```bash
sudo systemctl enable --now mariadb
sudo mariadb-secure-installation
```

Some packages call the last utility `mysql_secure_installation`. Keep root administration local; remove unneeded anonymous/test access.

Open `sudo mariadb` and run, replacing the placeholder with a strong local password:

```sql
CREATE DATABASE slurm_acct_db;
CREATE USER 'slurm'@'localhost' IDENTIFIED BY 'REPLACE_WITH_LOCAL_SECRET';
GRANT ALL PRIVILEGES ON slurm_acct_db.* TO 'slurm'@'localhost';
FLUSH PRIVILEGES;
EXIT;
```

Create `/etc/slurm/slurmdbd.conf` on ctl only:

```ini
AuthType=auth/munge
DbdHost=ctl
DbdPort=6819
SlurmUser=slurm
LogFile=/var/log/slurm/slurmdbd.log
PidFile=/run/slurmdbd.pid
StorageType=accounting_storage/mysql
StorageHost=localhost
StorageUser=slurm
StoragePass=REPLACE_WITH_THE_SAME_LOCAL_SECRET
StorageLoc=slurm_acct_db
```

This private configuration is deliberately not committed. Ensure the installed service unit supports these paths.

```bash
sudo chown slurm:slurm /etc/slurm/slurmdbd.conf
sudo chmod 600 /etc/slurm/slurmdbd.conf
sudo install -d -o slurm -g slurm -m 755 /var/log/slurm
sudo restorecon -RF /etc/slurm /var/log/slurm
sudo systemctl enable --now slurmdbd
sudo systemctl status slurmdbd --no-pager -l
sudo sacctmgr -i add cluster project
```

For a larger deployment, review [SchedMD accounting and database recommendations](https://slurm.schedmd.com/accounting.html). MariaDB stays local to ctl and does not need network exposure.

## 7. Slurm configuration

Inspect **cn1** resources:

```bash
sudo slurmd -C
free -m
```

Use the topology reported by this VM. [config/slurm.conf](../config/slurm.conf) records two CPUs and `RealMemory=1700`; do not copy these values to a differently sized VM. Leave memory for the OS. The partition is `debug` with a one-hour maximum; `SrunPortRange` is 60001–60010.

Copy the repository's `config/slurm.conf` to `/etc/slurm/slurm.conf` on **both** VMs (create `/etc/slurm` if needed), owned by root with mode 644. One transfer route is `scp -F /tmp/mini-hpc-ctl-ssh.conf config/slurm.conf default:/home/vagrant/slurm.conf` from the Mac, then `sudo install -m 644 /home/vagrant/slurm.conf /etc/slurm/slurm.conf` on ctl; repeat using cn1's SSH config and alias.

The exported config enables `proctrack/cgroup`, `task/cgroup,task/affinity`, and cgroup accounting. The measured cluster's `cgroup.conf` was not included. Review [the version-matched cgroup documentation](https://slurm.schedmd.com/cgroup.conf.html). For a fresh cgroup-v2 build, [config/cgroup.conf.example](../config/cgroup.conf.example) is a starting point, not a historical export. Copy/adapt it as `/etc/slurm/cgroup.conf` on cn1 and any host where the installed plugins require it. Verify systemd delegation and the packaged slurmd unit. Do not claim enforcement until tested.

Prepare directories:

**ctl**:

```bash
sudo install -d -o slurm -g slurm -m 755 /var/spool/slurmctld /var/log/slurm
sudo restorecon -RF /var/spool/slurmctld /var/log/slurm /etc/slurm
```

**cn1**:

```bash
sudo install -d -o root -g root -m 755 /var/spool/slurmd
sudo install -d -o slurm -g slurm -m 755 /var/log/slurm
sudo restorecon -RF /var/spool/slurmd /var/log/slurm /etc/slurm
```

`slurmd` normally runs as root so it can launch work as the submitting user. Start services after the private-network firewall is prepared.

## 8. Firewall

First inspect existing zones: `sudo firewall-cmd --get-active-zones`. Ensure rules apply to traffic from the actual private interface/source, not just the default zone.

For a fresh isolated lab, on both VMs create a source-based zone (do not recreate an existing zone or duplicate a source assignment):

```bash
sudo firewall-cmd --permanent --new-zone=hpc
sudo firewall-cmd --permanent --zone=hpc --add-source=192.168.56.0/24
sudo firewall-cmd --permanent --zone=hpc --add-service=ssh
sudo firewall-cmd --permanent --zone=hpc --add-port=60001-60010/tcp
```

On ctl:

```bash
sudo firewall-cmd --permanent --zone=hpc --add-port=6817/tcp
sudo firewall-cmd --permanent --zone=hpc --add-port=6819/tcp
sudo firewall-cmd --permanent --zone=hpc --add-service=nfs
```

On cn1:

```bash
sudo firewall-cmd --permanent --zone=hpc --add-port=6818/tcp
```

On both:

```bash
sudo firewall-cmd --reload
sudo firewall-cmd --zone=hpc --list-all
```

This storage guide uses NFSv4 (TCP 2049); NFSv3 requires additional service/port planning. The callback range permits srun launches from either VM. Keep MariaDB local. Munge uses local sockets, not a dedicated network port.

Now start **ctl**: `sudo systemctl enable --now slurmctld`; **cn1**: `sudo systemctl enable --now slurmd`. Inspect `systemctl status` and the journal if a service fails.

## 9. NFS shared project storage

**ctl, vagrant**:

```bash
sudo mkdir -p /shared/project
sudo nano /etc/exports
```

Add the [recorded export](../config/exports), adapting the client address if needed:

```text
/shared/project 192.168.56.11(rw,sync,no_subtree_check)
```

`sync` prioritizes acknowledged-write durability; `no_subtree_check` avoids extra subtree checks. Normal ownership/permissions and default root squashing still apply.

```bash
sudo systemctl enable --now nfs-server
sudo exportfs -rav
sudo exportfs -v
```

**cn1, vagrant**:

```bash
sudo mkdir -p /shared/project
sudo mount -t nfs -o vers=4 ctl:/shared/project /shared/project
findmnt -T /shared/project
```

Edit `/etc/fstab` after the Vagrant-managed section. The [saved mount record](../config/cn1-nfs-mount.txt) contains source/target/type/options, not the final two fstab fields. A complete fresh-build entry is:

```text
ctl:/shared/project /shared/project nfs defaults,vers=4,_netdev,nofail,x-systemd.automount 0 0
```

`_netdev` marks network dependency; `nofail` permits boot without the share; automount connects on access. The final zeros disable traditional dump selection and local boot-time fsck for this remote filesystem.

```bash
sudo findmnt --verify --verbose
sudo systemctl daemon-reload
cd ~
sudo umount /shared/project
sudo systemctl start shared-project.automount
ls /shared/project
findmnt -T /shared/project
```

The explicit `vers=4` is a fresh-build clarification; it was not present in the supplied mount record.

## 10. Deploy the repository and permissions

**Mac, repository root**, reuse the ctl SSH config from step 5:

```bash
tar -czf /tmp/mini-hpc-source.tar.gz \
  README.md Vagrantfile .gitignore scripts jobs config docs reports
scp -F /tmp/mini-hpc-ctl-ssh.conf /tmp/mini-hpc-source.tar.gz \
  default:/home/vagrant/mini-hpc-source.tar.gz
```

**ctl, vagrant, fresh deployment**:

```bash
sudo tar -xzf /home/vagrant/mini-hpc-source.tar.gz -C /shared/project
sudo mkdir -p /shared/project/results /shared/project/containers
sudo chown vagrant:researcher /shared/project
sudo chmod 2775 /shared/project
sudo chown -R researcher:researcher /shared/project/scripts /shared/project/jobs \
  /shared/project/results /shared/project/reports /shared/project/containers
sudo chmod 2775 /shared/project/scripts /shared/project/jobs \
  /shared/project/results /shared/project/reports /shared/project/containers
sudo chown -R root:root /shared/project/config /shared/project/docs
sudo find /shared/project/config /shared/project/docs -type d -exec chmod 755 {} +
sudo find /shared/project/config /shared/project/docs -type f -exec chmod 644 {} +
```

These workload directories use the primary researcher's group. Adding a second Linux/Slurm user does not automatically grant it write access to these directories. Local copies of system configuration remain administrator-controlled; credentials are never deployed into the share. Setgid controls group inheritance, not the umask or automatic write permission on every new file.

Add the Slurm association on ctl:

```bash
sudo sacctmgr -i add account research Cluster=project Description="Research team"
sudo sacctmgr -i add user researcher Account=research Cluster=project
sudo sacctmgr -i modify user where Name=researcher Cluster=project set DefaultAccount=research
sudo sacctmgr show assoc where Cluster=project User=researcher format=Cluster,Account,User
```

No QoS, budget, or association-enforcement policy is implied by these commands. The account organizes accounting.

Checkpoint: on cn1 as researcher, write `echo 'NFS test' > /shared/project/results/nfs-test.txt`; read the same file on ctl. Then on ctl as researcher:

```bash
scontrol ping
sinfo -N -l
srun --account=research --partition=debug --ntasks=1 --cpus-per-task=1 \
  --mem=256M --time=00:01:00 --chdir=/shared/project hostname
```

Expected hostname: cn1. Inspect service logs and resolve the reported problem before resuming a down/drained node.

## 11. Prepare the Python container

**ctl, researcher**:

```bash
srun --account=research --partition=debug --ntasks=1 --cpus-per-task=1 \
  --mem=1G --time=00:10:00 --chdir=/shared/project \
  apptainer pull /shared/project/containers/python314.sif docker://python:3.14-slim
```

The registry image is converted to Apptainer SIF; Docker is not required. On ARM64, the selected image must support ARM64. No image is committed to Git.

Verify and record:

```bash
srun --account=research --partition=debug --ntasks=1 --cpus-per-task=1 \
  --mem=256M --time=00:02:00 --chdir=/shared/project \
  apptainer exec --cleanenv /shared/project/containers/python314.sif python --version
```

On cn1 as researcher:

```bash
sha256sum /shared/project/containers/python314.sif \
  > /shared/project/containers/python314.sif.sha256
```

The mutable `python:3.14-slim` tag can change. The original measured image reported Python 3.14.11, but a new pull may differ. Record the actual version and registry digest; use an immutable image reference or retained SIF for stronger reproducibility. A local SIF checksum identifies the downloaded artifact but does not pin future tag downloads.

## 12. Validate, benchmark, and reboot

Use the [researcher guide](usage.md) to test batch, interactive, and container jobs, then the [experiment guide](experiments.md). Submitted reports copied into the deployment are historical evidence; new report generation replaces derived files there. The Mac Git checkout remains a separate original record.

When no jobs run, perform a reboot recovery check. Shut down cn1, then ctl; start ctl before cn1. On ctl check:

```bash
systemctl is-active munge mariadb slurmdbd slurmctld nfs-server
scontrol ping
sinfo -N -l
```

On cn1:

```bash
systemctl is-active munge slurmd shared-project.automount
ls /shared/project
findmnt -T /shared/project
```

Submit a new researcher job and check `sacct` on ctl. A complete reboot validation was not supplied with the original results; do not claim it has passed until performed.

From the Mac, stop safely with `vagrant halt` and start again with `vagrant up`. Sleeping the host can interrupt VMs and networking. For a long terminal experiment, keep the host awake and the terminal connected.

## 13. Add researcher2

`researcher2` is a second regular Linux user associated with the existing Slurm account `research`. It needs a matching identity on **both ctl and cn1**; creating the account only on ctl causes jobs on cn1 to fail user-name resolution.

### Check availability on both VMs

**Both VMs, as vagrant**:

```bash
getent passwd researcher2
getent group researcher2
getent passwd 2001
getent group 2001
```

Proceed only if the name and IDs are unused. If the account already exists, verify its identity and home directory instead of recreating or renumbering it.

### Create the matching account on both VMs

```bash
sudo groupadd --gid 2001 researcher2
sudo useradd --uid 2001 --gid researcher2 --create-home \
  --shell /bin/bash researcher2
id researcher2
ls -ld /home/researcher2
```

Expected UID and primary GID: 2001 on both VMs. Each `/home/researcher2` is local to its VM; the directories are not automatically shared. No separate `/shared/project/researcher2` directory is required or created here.

### Set the password and accounting association on ctl

**ctl, as vagrant**:

```bash
sudo passwd researcher2
sudo sacctmgr -i add user researcher2 Account=research Cluster=project
sudo sacctmgr -i modify user where Name=researcher2 Cluster=project set DefaultAccount=research
sudo sacctmgr show assoc where Cluster=project User=researcher2 format=Cluster,Account,User
```

No password is required on cn1 for Slurm job launch. Do not grant sudo privileges. This user joins the same Slurm accounting account, not the first researcher's Linux group.

### Verify scheduled execution

From ctl as vagrant, open a researcher2 login shell:

```bash
sudo su - researcher2
```

Inside that shell:

```bash
srun --account=research --partition=debug --ntasks=1 --cpus-per-task=1 \
  --mem=256M --time=00:01:00 --chdir=/tmp \
  bash -c 'hostname; whoami'
exit
```

Expected output: `cn1`, then `researcher2`. The test prints to the terminal, creates no shared result directory, and uses `/tmp` as the job working directory. Perform it when benchmark collection has finished.

The first researcher owns the existing workload/result directories. `researcher2` can read accessible project files but cannot assume write access to them. Its private home directories remain separate. If persistent shared outputs are needed later, the administrator must deliberately configure suitable shared write access; do not reuse the primary researcher's fixed output paths without permission.

The earlier failed test reported missing `/home/researcher2` and an unresolved UID 2001 on cn1. The successful retest was not supplied with the benchmark evidence; the commands above are the required verification, not a claim that it already passed. All 40 published benchmark measurements belong to the primary researcher workflow.

## What to record for your rebuild

Save OS/architecture, box/provider versions, Slurm/RPM list, Python versions, GCC version/flags, Apptainer version, image digest/checksum, actual node resources, and the non-secret local cgroup/network configuration. Do not publish Munge keys, SSH private keys, database credentials, or VM state.
