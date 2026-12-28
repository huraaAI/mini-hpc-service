# Troubleshooting

[← README](../README.md) · [Setup](setup.md) · [Usage](usage.md)

## NFS mount hangs although ping works

**Observed and resolved in the original project.** The controller firewall blocked NFS. Ping tests ICMP reachability; it does not prove a TCP service is accessible.

On ctl as administrator:

```bash
sudo systemctl status nfs-server --no-pager
sudo exportfs -v
sudo firewall-cmd --get-active-zones
```

Inspect the zone handling private cluster traffic and permit NFS there, persistently, then reload. The [setup guide](setup.md#8-firewall) gives a private-network example. Do not open unrelated services on the public/NAT interface.

## Automount: path is already a mount point

A manual mount exists. On cn1, when no jobs/processes use the share:

```bash
cd ~
sudo umount /shared/project
sudo systemctl daemon-reload
sudo systemctl start shared-project.automount
ls /shared/project
```

Access triggers the mount. Do not force-unmount active project storage.

## fstab modified, but systemd still uses the old version

On cn1:

```bash
sudo systemctl daemon-reload
sudo findmnt --verify --verbose
```

`findmnt --verify` checks saved configuration; it does not prove that the NFS server is reachable.

## Permission denied on shared storage

```bash
whoami
id
ls -ld /shared/project /shared/project/results
```

Check numeric UID/GID consistency and directory permissions. Server-side administration should be done on ctl with sudo. NFS normally root-squashes requests from client root; do not disable that protection just to work around ownership mistakes.

`sudo command > file` does not elevate the shell's redirection. On ctl, use `sudo tee FILE` when an administrator must write protected content. Never use shared writable project directories to store credentials.

## Researcher cannot use sudo

Expected. Return to the administrator shell with `exit` if the researcher shell was opened from it. Regular job submission does not need sudo.

## cn1 cannot resolve a researcher UID / home is missing

A Linux account created only on ctl is insufficient. On cn1 inspect:

```bash
getent passwd researcher
getent passwd 2000
id researcher
ls -ld /home/researcher
```

Create a matching account on both machines only after checking name/ID availability. For an additional researcher, choose another unused matching ID and add its Slurm association. Slurm does not create Linux users or copy local home directories.

## Jobs cannot reach the controller

On the submission node:

```bash
getent hosts ctl
scontrol ping
```

On ctl:

```bash
sudo systemctl status slurmctld --no-pager -l
sudo journalctl -u slurmctld -n 50 --no-pager
```

Check Munge, clocks, matching configuration, firewall, and logs. `srun` also needs callback connectivity; the exported configuration reserves TCP 60001–60010.

## sacct cannot reach ctl:6819

On ctl:

```bash
sudo systemctl status slurmdbd --no-pager -l
sudo ss -ltnp
```

If accounting works locally but not from cn1, inspect hostname resolution, routing, listener binding, and the private-network firewall rule for TCP 6819. The original session established that accounting worked on ctl; it did not conclusively diagnose or fix the cn1 reachability failure.

If only headings appear, query a known job ID as its owner to avoid misleading date/name/user filters:

```bash
sacct -j JOBID --format=JobID,User,State,ExitCode
```

## Node is DOWN, DRAIN, or has invalid resources

Inspect the reason:

```bash
scontrol show node cn1
```

On cn1:

```bash
sudo systemctl status slurmd --no-pager -l
sudo journalctl -u slurmd -n 50 --no-pager
sudo slurmd -C
```

Fix topology, memory, authentication, or connectivity first. Then, if appropriate, resume on ctl:

```bash
sudo scontrol update NodeName=cn1 State=RESUME
```

## cgroup/systemd initialization fails

The exported slurm.conf enables cgroup plugins. Check the installed Slurm release, `/sys/fs/cgroup`, systemd delegation, the slurmd unit, and local cgroup configuration. The supplied `cgroup.conf.example` is a fresh-build example, not proof of the original cluster's enforcement settings.

```bash
stat -fc %T /sys/fs/cgroup
systemctl cat slurmd
sudo journalctl -u slurmd -n 80 --no-pager
```

Use version-matched SchedMD documentation. Do not disable containment or add broad privileges just to hide an error.

## Cluster ID mismatch

This happened during initial cluster/accounting setup. Controller state and database identity were inconsistent. Back up state and the database, inspect cluster registration, and follow a recovery plan. Do not delete state markers as a generic repair for an established cluster.

## Interactive shell timed out

The requested `--time` expired. Request a suitable allowed time or exit earlier. A shell launched from cn1 may look like the old prompt because the hostname does not change; inspect `echo "$SLURM_JOB_ID"` immediately inside the session.

## Runner refuses an existing results directory

This protects completed evidence. Export reports, then deliberately archive that completed experiment as described in [experiments](experiments.md#6-repeat-without-losing-an-earlier-run). Do not delete or move live job files.

## Report validation fails

Read the exact error. Check missing files, failed jobs, workload size, thread count, hostname, and whether a rerun was mixed into the measured directory. Preserve failures and document/repeat the experiment deliberately; do not silently cherry-pick measurements.

## VMware networking or Internet stops working

Check VMware's NAT/DHCP services, VM interfaces, hostname resolution, and routes. The original setup recovered from VMware networking failures after Fusion was closed and reopened. Inspect the NAT and private routes before changing them. Persist private connections with `ipv4.never-default yes` when appropriate; actual interface names vary.

## SELinux denial

```bash
ls -Z /path/to/file
sudo ausearch -m AVC -ts recent
sudo restorecon -RF /appropriate/standard/path
```

Correct labels and investigate policy for the specific service. Do not disable SELinux or generate broad allow rules without understanding the denial.
