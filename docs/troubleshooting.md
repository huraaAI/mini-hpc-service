# Troubleshooting report

[← README](../README.md) · [Setup guide](setup.md)

Issues encountered while building the cluster, their causes, and the fixes recorded during setup.

## Resolved during the build

| Problem | Cause | How it was resolved |
|---|---|---|
| **Vagrant remained at “Waiting for the VM to receive an address”** | Address assignment through VMware's NAT/DHCP network stalled. | Restarted the VMware environment and retried `vagrant up`; the VM received an address and started successfully. |
| **The VMs could not access the internet** | A default route on the private network competed with the NAT route. | Removed the private network's default route so internet traffic used NAT while communication between nodes used the private network. |
| **NetworkManager could not save the connection configuration** | The connection file had an incorrect SELinux label. | Restored the expected label with `restorecon`, allowing NetworkManager to save the configuration. |
| **`cn1` could not mount the NFS share** | The controller's firewall blocked NFS traffic. | Allowed NFS traffic through the firewall and mounted `/shared/project` successfully on `cn1`. |
| **Slurm failed after accounting was enabled** | The cluster ID saved by the controller differed from the ID registered in the accounting database. | Removed the conflicting cluster ID state marker and restarted `slurmctld`; the controller started successfully. |

The cluster ID repair addressed a specific initial-setup mismatch. It did not require deleting the entire Slurm state directory.

## NFS automount conflict

| Problem | Cause | Documented fix |
|---|---|---|
| **Automount reported “already a mount point”** | `/shared/project` was already mounted manually when the automount service started. | Leave the shared directory, unmount the manual mount, then start `shared-project.automount` and access the directory to trigger mounting. |

The [shared-storage setup](setup.md#9-configure-shared-storage) includes this sequence. Its application to the original incident has not been confirmed.

## Additional correction: researcher2 write access

| Problem | Cause | Documented fix |
|---|---|---|
| **`researcher2` lacked write access to the shared result folders** | Slurm account membership did not grant Linux filesystem permissions. | Add `researcher2` to the Linux group `researcher` on both nodes, configure shared group permissions and default ACLs on `ctl`, then start a new login session. |

The [account setup](setup.md#3-create-linux-accounts) and [workspace setup](setup.md#10-prepare-the-project-workspace) include the changes and write tests for both researchers. The instructions have been updated; applying and testing this correction on the existing VMs has not been confirmed.
