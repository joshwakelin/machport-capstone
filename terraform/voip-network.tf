locals {
  sip_trunk = contains(var.sites, "hq") && contains(var.sites, "pstn")

  sip_trunk_routes = local.sip_trunk ? {
    hq   = local.subnets["pstn-public"].cidr
    pstn = "${local.servers.sbc01.ip}/32"
  } : {}

  voip_rules = {
    sbc01 = [
      { desc = "SIP TLS from carrier01", proto = "tcp", from = 5061, to = 5061, cidr = "${local.servers.carrier01.ip}/32" },
      { desc = "SIP TLS from pbx01", proto = "tcp", from = 5061, to = 5061, cidr = "${local.servers.pbx01.ip}/32" },
      { desc = "Call audio from the phone network", proto = "udp", from = 10000, to = 20000, cidr = local.subnets["pstn-public"].cidr },
      { desc = "Call audio from pbx01", proto = "udp", from = 10000, to = 20000, cidr = "${local.servers.pbx01.ip}/32" },
    ]
    pbx01 = [
      { desc = "SIP TLS from sbc01", proto = "tcp", from = 5061, to = 5061, cidr = "${local.servers.sbc01.ip}/32" },
      { desc = "SIP TLS from office phones", proto = "tcp", from = 5061, to = 5061, cidr = local.subnets["hq-users"].cidr },
      { desc = "SIP TLS from the branch", proto = "tcp", from = 5061, to = 5061, cidr = local.vpcs.branch.cidr },
      { desc = "SIP TLS from WireGuard softphones", proto = "tcp", from = 5061, to = 5061, cidr = local.wireguard_cidr },
      { desc = "Call audio from sbc01", proto = "udp", from = 10000, to = 20000, cidr = "${local.servers.sbc01.ip}/32" },
      { desc = "Call audio from office phones", proto = "udp", from = 10000, to = 20000, cidr = local.subnets["hq-users"].cidr },
      { desc = "Call audio from the branch", proto = "udp", from = 10000, to = 20000, cidr = local.vpcs.branch.cidr },
      { desc = "Call audio from WireGuard softphones", proto = "udp", from = 10000, to = 20000, cidr = local.wireguard_cidr },
    ]
    siem01 = [
      { desc = "Syslog from HQ servers", proto = "tcp", from = 514, to = 514, cidr = local.vpcs.hq.cidr },
      { desc = "Syslog from Branch servers", proto = "tcp", from = 514, to = 514, cidr = local.vpcs.branch.cidr },
    ]
    carrier01 = [
      { desc = "SIP TLS from sbc01", proto = "tcp", from = 5061, to = 5061, cidr = "${local.servers.sbc01.ip}/32" },
      { desc = "Certificate downloads from sbc01", proto = "tcp", from = 443, to = 443, cidr = "${local.servers.sbc01.ip}/32" },
    ]
  }
}

resource "aws_vpc_peering_connection" "sip" {
  count       = local.sip_trunk ? 1 : 0
  vpc_id      = aws_vpc.vpc["hq"].id
  peer_vpc_id = aws_vpc.vpc["pstn"].id
  auto_accept = true
  tags        = { Name = "hq-pstn-sip-trunk" }
}

resource "aws_security_group" "voip" {
  for_each    = { for name, rules in local.voip_rules : name => rules if contains(keys(local.active_servers), name) }
  name        = "${each.key}-voip"
  description = "SIP and call audio for ${each.key}"
  vpc_id      = aws_vpc.vpc[local.active_servers[each.key].vpc].id

  dynamic "ingress" {
    for_each = each.value
    content {
      description = ingress.value.desc
      protocol    = ingress.value.proto
      from_port   = ingress.value.from
      to_port     = ingress.value.to
      cidr_blocks = [ingress.value.cidr]
    }
  }

  tags = { Name = "${each.key}-voip" }
}
