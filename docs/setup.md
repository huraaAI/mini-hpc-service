# Cluster Setup Guide
Build a two-node Slurm cluster with authentication, job accounting, and shared storage.

[← README](../README.md) · [User guide](usage.md) · [Benchmarks](experiments.md)

## Before you begin
Follow these steps for a **fresh installation**. Run administrator commands as `vagrant` unless another user is shown. Resolve failed checks before continuing.

| Node | Address | Role |
|---|---|---|
| `ctl` | `192.168.56.10` | Login, scheduling, accounting, and NFS storage |
| `cn1` | `192.168.56.11` | Job execution |

The project used Fedora 43 ARM64 and locally built Slurm 26.11.1 RPMs. The package route below is a simpler rebuild option; package versions and service paths must match your installation. 

> **Note:** These instructions are based on the working project environment; a fresh installation has not yet been fully tested.

## Contents

- [1. Create the virtual machines](#1-create-the-virtual-machines)
- [2. Configure networking](#2-configure-networking)
- [3. Create Linux accounts](#3-create-linux-accounts)
- [4. Install cluster software](#4-install-cluster-software)
- [5. Configure Munge authentication](#5-configure-munge-authentication)
- [6. Configure accounting](#6-configure-accounting)
- [7. Configure Slurm](#7-configure-slurm)
- [8. Configure the private-network firewall](#8-configure-the-private-network-firewall)
- [9. Configure shared storage](#9-configure-shared-storage)
- [10. Prepare the project workspace](#10-prepare-the-project-workspace)
- [11. Register researchers with Slurm](#11-register-researchers-with-slurm)
- [12. Prepare the Python container](#12-prepare-the-python-container)
- [13. Validate the cluster](#13-validate-the-cluster)
- [Shutdown and restart](#shutdown-and-restart)
- [Next steps](#next-steps)

<a id="1-prerequisites-and-vms"></a>

## 1. Create the virtual machines
Create the controller and compute VMs, then confirm their operating system and architecture.

**Run on:** Mac · **User:** your host account

Install VMware Fusion, Vagrant, and [VMware Utility](https://developer.hashicorp.com/vagrant/docs/providers/vmware/installation). 
Allow 2 vCPUs and 2 GiB RAM per VM, plus enough memory and disk space for the host.
From the repository root:

```bash
vagrant plugin install vagrant-vmware-desktop
```

```bash
vagrant validate
vagrant up --provider=vmware_desktop
```
Open a terminal for each node:

```bash
vagrant ssh default
```

```bash
vagrant ssh cn1
```

`default` connects to `ctl`. The [Vagrantfile](../Vagrantfile) pins the ARM64 box and disables `/vagrant` syncing. Other architectures need an adapted box/provider.

**Verify — both nodes**

```bash
hostname
cat /etc/os-release
uname -m
```

**Expected result:** The hostnames are `ctl` and `cn1`, with the intended OS and ARM64 architecture.

<a id="2-networking-and-base-tools"></a>

## 2. Configure networking
Enable name resolution, clock synchronization, and communication between the nodes.

**Run on:** `ctl` and `cn1` · **User:** `vagrant`

```bash
sudo dnf install -y nano python3 nfs-utils chrony firewalld \
  NetworkManager openssh-clients
sudo systemctl enable --now chronyd firewalld
sudo nano /etc/hosts
```

**Configuration:** `/etc/hosts`
Preserve existing entries and add:

```text
192.168.56.10 ctl
192.168.56.11 cn1
```

**Verify — both nodes**

```bash
getent hosts ctl cn1
ip -4 -brief address
ip route
chronyc tracking
```

Ping the other node.

**Expected result:** Both nodes can reach each other, clocks are synchronized, and internet traffic uses NAT. If the private connection adds an incorrect default route, find its name with `nmcli connection show`, then set:

```bash
sudo nmcli connection modify "PRIVATE_CONNECTION_NAME" \
  ipv4.never-default yes ipv6.never-default yes
```

<a id="13-add-researcher2"></a>

<a id="3-create-service-and-researcher-accounts"></a>

## 3. Create Linux accounts

**Run on:** `ctl` and `cn1` · **User:** `vagrant`

Use matching Linux identities so Slurm and NFS recognize the same users.

| Account | UID / primary GID | Purpose |
|---|---|---|
| `munge` | 1001 / 1001 | Authentication service |
| `slurm` | 1002 / 1002 | Slurm services |
| `researcher` | 2000 / 2000 | Cluster user |
| `researcher2` | 2001 / 2001 | Cluster user |

Check the names and numeric IDs with `getent passwd NAME_OR_ID` and `getent group NAME_OR_ID`. 
Create accounts only when those names and IDs are unused:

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
sudo groupadd --gid 2001 researcher2
sudo useradd --uid 2001 --gid researcher2 --create-home \
  --shell /bin/bash researcher2
```

Add `researcher2` to the shared Linux group on **both nodes**:

```bash
sudo usermod -aG researcher researcher2
```

Start a new login session after changing group membership. The Linux group `researcher` grants workspace access; the Slurm account `research` tracks jobs.

**Verify — both nodes**

```bash
id munge
id slurm
id researcher
id researcher2
```

**Run on:** `ctl` · **User:** `vagrant`

Set login passwords:

```bash
sudo passwd researcher
sudo passwd researcher2
```
Neither researcher needs sudo access or a password on cn1 for Slurm job launch. Home directories stay local to each node. Both users are associated with Slurm account `research` in [step 11](#11-register-researchers-with-slurm).
## 4. Install cluster software
Install the services and tools required by each node.
Use **one Slurm installation method** and the same version on both nodes.

**Run on:** `ctl` and `cn1` · **User:** `vagrant`

**Package route — check availability:**

```bash
dnf info slurm slurm-slurmctld slurm-slurmd slurm-slurmdbd
```

**Run on:** `ctl` · **User:** `vagrant`

```bash
sudo dnf install -y munge slurm slurm-slurmctld slurm-slurmdbd mariadb-server
```

**Run on:** `cn1` · **User:** `vagrant`

```bash
sudo dnf install -y munge slurm slurm-slurmd gcc libgomp apptainer
```

<details>
<summary>Alternative: build local Slurm RPMs (project approach)</summary>
Install Munge and the node-specific database/compiler/container packages above, but replace the Slurm repository packages with locally built RPMs. Obtain an official [SchedMD source release](https://www.schedmd.com/download-slurm/) and verify its published integrity information. Build on the target OS/architecture.

```bash
sudo dnf install -y rpm-build rpmdevtools gcc gcc-c++ make autoconf automake \
  munge-devel hwloc-devel dbus-devel libbpf-devel numactl-devel openssl-devel \
  pam-devel readline-devel ncurses-devel perl-devel perl-ExtUtils-MakeMaker
rpmdev-setuptree
```
Also install the MariaDB development package required by the selected release. Then build:

```bash
rpmbuild -ta /path/to/slurm-VERSION.tar.bz2
find ~/rpmbuild/RPMS -name '*.rpm'
```
Install the appropriate base/client/controller/database RPMs on ctl and base/client/compute RPMs on cn1 with `sudo dnf install /path/to/package.rpm`. Resolve missing build dependencies; keep source and RPM version records. See the [upstream build guide](https://slurm.schedmd.com/quickstart_admin.html#building-and-installing-slurm).

</details>

**Verify:** Compare `sinfo --version` on ctl, `slurmd -V` on cn1, and `rpm -qa 'slurm*'` on both. Check `gcc --version` and `apptainer --version` on cn1.

## 5. Configure Munge authentication
Use one shared key for both nodes.

**Run on:** `ctl` · **User:** `vagrant`
Generate the key once:

```bash
sudo install -d -o munge -g munge -m 700 /etc/munge
sudo mungekey --create
sudo chown munge:munge /etc/munge/munge.key
sudo chmod 400 /etc/munge/munge.key
sudo restorecon -v /etc/munge/munge.key
sudo install -o vagrant -g vagrant -m 600 \
  /etc/munge/munge.key /home/vagrant/munge.key
```

**Run on:** Mac · **User:** your host account
Transfer the key to `cn1`:

```bash
vagrant ssh-config default > /tmp/mini-hpc-ctl-ssh.conf
vagrant ssh-config cn1 > /tmp/mini-hpc-cn1-ssh.conf
scp -F /tmp/mini-hpc-ctl-ssh.conf default:/home/vagrant/munge.key /tmp/mini-hpc-munge.key
chmod 600 /tmp/mini-hpc-munge.key
scp -F /tmp/mini-hpc-cn1-ssh.conf /tmp/mini-hpc-munge.key cn1:/home/vagrant/munge.key
```

**Run on:** `cn1` · **User:** `vagrant`
Install the key:

```bash
sudo install -d -o munge -g munge -m 700 /etc/munge
sudo install -o munge -g munge -m 400 \
  /home/vagrant/munge.key /etc/munge/munge.key
sudo restorecon -v /etc/munge/munge.key
rm /home/vagrant/munge.key
```
Delete `/home/vagrant/munge.key` on ctl and `/tmp/mini-hpc-munge.key` on the Mac after transfer. Keep the two SSH config files for later copies. Never commit the key or regenerate it on only one node.

**Run on:** `ctl` and `cn1` · **User:** `vagrant`

```bash
sudo systemctl enable --now munge
```

**Verify — both nodes**

```bash
munge -n | unmunge
```

**Expected result:** The local decode succeeds. If inter-node SSH is configured, also test `munge -n | ssh cn1 unmunge` from ctl and the reverse from cn1.

## 6. Configure accounting
Create the local database and configure the Slurm accounting daemon on `ctl`.

**Run on:** `ctl` · **User:** `vagrant`

```bash
sudo systemctl enable --now mariadb
sudo mariadb-secure-installation
```
The security utility may be named `mysql_secure_installation`. Keep database administration local and remove anonymous/test access.
Open `sudo mariadb` and run the following with your own password:

```sql
CREATE DATABASE slurm_acct_db;
CREATE USER 'slurm'@'localhost' IDENTIFIED BY 'REPLACE_WITH_LOCAL_SECRET';
GRANT ALL PRIVILEGES ON slurm_acct_db.* TO 'slurm'@'localhost';
FLUSH PRIVILEGES;
EXIT;
```
Create `/etc/slurm` if needed, then edit `/etc/slurm/slurmdbd.conf` with `sudo nano`. Use the same database password:

**Configuration:** `/etc/slurm/slurmdbd.conf`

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
Protect the file and start accounting. Confirm the paths match the installed service unit:

```bash
sudo chown slurm:slurm /etc/slurm/slurmdbd.conf
sudo chmod 600 /etc/slurm/slurmdbd.conf
sudo install -d -o slurm -g slurm -m 755 /var/log/slurm
sudo restorecon -RF /etc/slurm /var/log/slurm
sudo systemctl enable --now slurmdbd
sudo systemctl status slurmdbd --no-pager -l
```

**Expected result:** `slurmdbd` is active. Keep `slurmdbd.conf` private and MariaDB local to ctl.

## 7. Configure Slurm
Install the shared cluster configuration and prepare the service directories.

**Run on:** `cn1` · **User:** `vagrant`
Inspect available resources:

```bash
sudo slurmd -C
free -m
```
Copy [config/slurm.conf](../config/slurm.conf) to `/etc/slurm/slurm.conf` on both nodes, owned by root with mode 644.

**Run on:** Mac · **User:** your host account

From the repository root, transfer the file:

```bash
scp -F /tmp/mini-hpc-ctl-ssh.conf config/slurm.conf default:/home/vagrant/slurm.conf
scp -F /tmp/mini-hpc-cn1-ssh.conf config/slurm.conf cn1:/home/vagrant/slurm.conf
```

**Run on:** `ctl` and `cn1` · **User:** `vagrant`

```bash
sudo install -d -m 755 /etc/slurm
sudo install -o root -g root -m 644 /home/vagrant/slurm.conf /etc/slurm/slurm.conf
```
Check the compute node’s resources with slurmd -C and adjust slurm.conf accordingly. 

This project uses 2 CPUs and allocates 1,700 MB of memory to jobs. Configure cgroup.conf on cn1 to support the resource-control plugins enabled in slurm.conf.

**Run on:** `ctl` · **User:** `vagrant`
Prepare service directories:

```bash
sudo install -d -o slurm -g slurm -m 755 /var/spool/slurmctld /var/log/slurm
sudo restorecon -RF /var/spool/slurmctld /var/log/slurm /etc/slurm
```

**Run on:** `cn1` · **User:** `vagrant`

```bash
sudo install -d -o root -g root -m 755 /var/spool/slurmd
sudo install -d -o slurm -g slurm -m 755 /var/log/slurm
sudo restorecon -RF /var/spool/slurmd /var/log/slurm /etc/slurm
```

> **Note:** Start the services after the firewall step. `slurmd` runs as root to launch jobs as their submitting users.

## 8. Configure the private-network firewall
Allow cluster services to communicate over the private network.

**Run on:** `ctl` and `cn1` · **User:** `vagrant`

Inspect `sudo firewall-cmd --get-active-zones`. For a fresh lab, create the following source-based zone; reuse it if it already exists and resolve any conflicting source assignment.

```bash
sudo firewall-cmd --permanent --new-zone=hpc
sudo firewall-cmd --permanent --zone=hpc --add-source=192.168.56.0/24
sudo firewall-cmd --permanent --zone=hpc --add-service=ssh
sudo firewall-cmd --permanent --zone=hpc --add-port=60001-60010/tcp
```

**Run on:** `ctl` · **User:** `vagrant`
Allow controller, accounting, and NFSv4 traffic:

```bash
sudo firewall-cmd --permanent --zone=hpc --add-port=6817/tcp
sudo firewall-cmd --permanent --zone=hpc --add-port=6819/tcp
sudo firewall-cmd --permanent --zone=hpc --add-service=nfs
```

**Run on:** `cn1` · **User:** `vagrant`
Allow compute daemon traffic:

```bash
sudo firewall-cmd --permanent --zone=hpc --add-port=6818/tcp
```

**Verify — both nodes** · **User:** `vagrant`

```bash
sudo firewall-cmd --reload
sudo firewall-cmd --zone=hpc --list-all
```

**Start Slurm:**

| Node | Command |
|---|---|
| ctl | `sudo systemctl enable --now slurmctld` |
| cn1 | `sudo systemctl enable --now slurmd` |

Check service status; use `journalctl -u SERVICE -b` if startup fails. The callback range supports `srun` from either node. This guide uses NFSv4; NFSv3 needs additional ports.

<a id="9-share-project-storage-with-nfs"></a>

## 9. Configure shared storage
Export `/shared/project` from `ctl` and mount it on `cn1`.

**Run on:** `ctl` · **User:** `vagrant`

```bash
sudo mkdir -p /shared/project
sudo nano /etc/exports
```

**Configuration:** `/etc/exports`
Add the export:

```text
/shared/project 192.168.56.11(rw,sync,no_subtree_check)
```

```bash
sudo systemctl enable --now nfs-server
sudo exportfs -rav
sudo exportfs -v
```

**Run on:** `cn1` · **User:** `vagrant`
Mount the share:

```bash
sudo mkdir -p /shared/project
sudo mount -t nfs -o vers=4 ctl:/shared/project /shared/project
findmnt -T /shared/project
```

**Configuration:** `/etc/fstab`
Add this line after the Vagrant-managed section:

```text
ctl:/shared/project /shared/project nfs defaults,vers=4,_netdev,nofail,x-systemd.automount 0 0
```
Validate the file and test automount:

```bash
sudo findmnt --verify --verbose
sudo systemctl daemon-reload
cd ~
sudo umount /shared/project
sudo systemctl start shared-project.automount
ls /shared/project
findmnt -T /shared/project
```

**Expected result:** `findmnt` shows the ctl export. Files at `/shared/project` are stored on ctl and accessible from both nodes.

<a id="10-prepare-project-files-in-shared-storage"></a>

## 10. Prepare the project workspace
The project programs and job scripts are created directly in `/shared/project` on ctl and accessed from cn1 through NFS.

**Run on:** `ctl` · **User:** `vagrant`
Create the directories and set ownership:

```bash
sudo mkdir -p /shared/project/{scripts,jobs,results,reports,containers}
sudo chown vagrant:researcher /shared/project
sudo chmod 2775 /shared/project
sudo chown researcher:researcher /shared/project/{scripts,jobs,results,reports,containers}
sudo chmod 2775 /shared/project/{scripts,jobs,results,reports,containers}
sudo dnf install -y acl
sudo chgrp -R researcher /shared/project
sudo chmod -R g+rwX /shared/project
sudo find /shared/project -type d -exec chmod g+s {} +
sudo find /shared/project -type d -exec setfacl -m d:u::rwx,d:g::rwx,d:m::rwx,d:o::rx {} +
```

Both researchers can write through the Linux group `researcher`. Setgid keeps new files in that group; default ACLs keep ordinary new files and directories group-writable. These commands also update existing workspace contents.

**Run on:** `ctl` · **User:** `vagrant` → `researcher`
Switch to `researcher` and create the files with a text editor:

```bash
sudo su - researcher
cd /shared/project
```
Use the repository files as references:

| Directory | Files to create |
|---|---|
| `scripts/` | [calculate_pi.py](../scripts/calculate_pi.py), [pi_openmp.c](../scripts/pi_openmp.c), [run_workload.sh](../scripts/run_workload.sh), [run_execution.sh](../scripts/run_execution.sh), [run_openmp.sh](../scripts/run_openmp.sh), [build_reports.py](../scripts/build_reports.py) |
| `jobs/` | [python_native.sh](../jobs/python_native.sh), [openmp.sh](../jobs/openmp.sh), [pi_container.sh](../jobs/pi_container.sh) |

For example, use `nano scripts/calculate_pi.py` to create the Python program. Save each file under its listed name. Results and reports are generated when the workloads run; the container is prepared in [step 12](#12-prepare-the-python-container).

Use distinct output filenames for each researcher to avoid overwriting results. Keep credentials outside the share. Run `exit` to return to `vagrant`.

**Verify — `cn1`, as `vagrant`:** Test writing as both researchers and editing each other's test files:

```bash
for user in researcher researcher2; do
  sudo -iu "$user" bash -c 'echo "$USER" > "/shared/project/results/nfs-$USER.txt"'
done
sudo -iu researcher2 bash -c 'echo "researcher2 write OK" >> /shared/project/results/nfs-researcher.txt'
sudo -iu researcher bash -c 'echo "researcher write OK" >> /shared/project/results/nfs-researcher2.txt'
```

On `ctl`, confirm both files are visible:

```bash
cat /shared/project/results/nfs-researcher.txt
cat /shared/project/results/nfs-researcher2.txt
```

<a id="register-both-researchers-with-slurm"></a>

## 11. Register researchers with Slurm
Associate both Linux users with the Slurm account used for job accounting.

**Run on:** `ctl` · **User:** `vagrant`

```bash
sudo sacctmgr -i add cluster project
sudo sacctmgr -i add account research Cluster=project Description="Research team"
for user in researcher researcher2; do
  sudo sacctmgr -i add user "$user" Account=research Cluster=project
  sudo sacctmgr -i modify user where Name="$user" Cluster=project set DefaultAccount=research
done
sudo sacctmgr show assoc where Cluster=project format=Cluster,Account,User
```

**Expected result:** Both users appear under `research`. This account groups job accounting records; it does not configure Linux permissions or enforce a quota.

<a id="11-prepare-the-python-container"></a>

## 12. Prepare the Python container
Create the Apptainer image used by the container workload.

**Run on:** `ctl` · **User:** `researcher` (switch with `sudo su - researcher`)

```bash
srun --account=research --partition=debug --ntasks=1 --cpus-per-task=1 \
  --mem=1G --time=00:10:00 --chdir=/shared/project \
  apptainer pull /shared/project/containers/python314.sif docker://python:3.14-slim
```

**Verify — container Python version**

```bash
srun --account=research --partition=debug --ntasks=1 --cpus-per-task=1 \
  --mem=256M --time=00:02:00 --chdir=/shared/project \
  apptainer exec --cleanenv /shared/project/containers/python314.sif python --version
```

**Run on:** `cn1` · **User:** `researcher`
Record the image checksum:

```bash
sha256sum /shared/project/containers/python314.sif \
  > /shared/project/containers/python314.sif.sha256
```
Docker is not required. The image must support ARM64. The `python:3.14-slim` tag can change, so retain the SIF or use an immutable registry digest for repeatable rebuilds. Record the actual Python version; a new image may differ from the published benchmark environment.

<a id="12-validate-and-run-workloads"></a>

## 13. Validate the cluster
Confirm that both researchers can submit jobs and that accounting records their completion.

**Verify — `ctl`** · **User:** `vagrant`
Check scheduling and test both users:

```bash
scontrol ping
sinfo -N -l
for user in researcher researcher2; do
  sudo -iu "$user" srun --account=research --partition=debug \
    --ntasks=1 --cpus-per-task=1 --mem=256M --time=00:01:00 \
    --chdir=/shared/project bash -c 'hostname; whoami; echo "$USER job write OK" > "/shared/project/results/job-write-$USER.txt"'
done
sacct --allusers --format=JobID,User,Account,State,ExitCode
```

**Expected result:** Each job prints `cn1` and its submitting username, and accounting records completion. Each job also writes `results/job-write-USERNAME.txt` in the shared workspace.

## Shutdown and restart
When the queue is empty, shut down cn1 before ctl; start ctl before cn1. Verify:

**Run on:** `ctl` · **User:** `vagrant`

```bash
systemctl is-active munge mariadb slurmdbd slurmctld nfs-server
scontrol ping
sinfo -N -l
```

**Run on:** `cn1` · **User:** `vagrant`

```bash
systemctl is-active munge slurmd shared-project.automount
ls /shared/project
findmnt -T /shared/project
```
Submit another job to confirm recovery. From the Mac, use `vagrant halt` to stop safely and `vagrant up` to restart.
Record OS, Slurm/RPM, Python, GCC, and Apptainer versions, node resources, and the container digest/checksum. Never publish Munge keys, SSH private keys, or database credentials.

## Next steps
Next, follow the [user guide](usage.md) for batch, interactive, and container jobs, then the [benchmark guide](experiments.md). Run benchmarks without competing jobs and preserve the published reports before generating new ones.
