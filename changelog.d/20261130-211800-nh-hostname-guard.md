type: Fixed

**nh no longer activates the configuration of another host.** `nh os switch --hostname <other>` stops with a message unless `--target-host` sends the configuration to that host. Before, a release step activated the house-desktop configuration on workhorse and stopped its network.
