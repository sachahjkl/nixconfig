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
    syncthingID = "H5ICYSX-L6CJ4RT-X7AVVUV-OYCL3GM-XZ2ZVIH-W74CP62-XSAQSDP-JBZNYQI";
    lan = "192.168.50.22";
    tailnet = "100.106.51.80";
  };

  house-desktop = {
    tailnet = "100.95.98.54";
    syncthingID = "RX2VB4J-MYNDZJP-HSX7CTE-AIQW6PG-5QPGELK-BXF5ERK-XVYVWJD-CKZWAQJ";
  };

  house-laptop = {
    tailnet = "100.125.200.109";
    syncthingID = "XEV45ES-4SYPVUS-DUCVFMZ-GXEH3XR-4TZ6WBT-42ZZL4L-BAPLN3H-R4TZ3QJ";
  };

  sacha-neo = {
    tailnet = "100.78.49.17";
    syncthingID = "X3LWCJX-U7O537Y-4TOZJLT-ZKMF4XA-O4YCZQ6-DLQ7FDH-ZAJSY7F-KMBRXQL";
  };

  pixel-8 = {
    tailnet = "100.89.201.104";
    syncthingID = "3KU5AFU-57IOWMT-MQBDZIE-2HM6QFH-BMSBB2U-5ILT4OW-GRGW74E-PDR4JQG";
  };

  workhorse = {
    tailnet = "100.70.122.107";
    syncthingID = "XT652GA-ZEXUXLP-FKGIUZE-TTHOEVT-PFJZSJR-Y2O5K4C-FIZEKAK-WPFZZQU";
    ipv4 = "141.94.218.228";
    ipv6 = "2001:41d0:306:ae4::1";
  };
}
