# Facts about the machines and the names they serve.
#
# A NixOS module cannot read another host's `config`, and the homelab writes the
# DNS records of workhorse. Keep each address here once, and read it from the
# host that owns it and from the host that points a name at it.
#
# The public IPv4 address of the homelab is dynamic: it is absent on purpose and
# the DNS reconciler reads it from the WAN at each push (see the wanARecords
# option of modules/cloudflare-dns.mod.nix).
{
  email = "sacha@sacha.house";

  homelab = {
    lan = "192.168.50.22";
    tailnet = "100.106.51.80";
  };

  workhorse = {
    ipv4 = "141.94.218.228";
    ipv6 = "2001:41d0:306:ae4::1";
  };
}
