# The network that the beacon runs in.
terraform {
  required_version = ">= 1.9"
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }
}

variable "zones" {
  type        = list(string)
  description = "Where to put a subnet"
  default     = ["eu-west-1a", "eu-west-1b"]
}

locals {
  tags = { app = "beacon", owner = "platform" }
}

resource "aws_vpc" "main" {
  cidr_block           = "10.0.0.0/16"
  enable_dns_hostnames = true
  tags                 = local.tags
}

resource "aws_subnet" "public" {
  for_each          = toset(var.zones)
  vpc_id            = aws_vpc.main.id
  availability_zone = each.value
  cidr_block        = cidrsubnet(aws_vpc.main.cidr_block, 8, index(var.zones, each.value))
  tags              = merge(local.tags, { Name = "beacon-${each.key}" })
}

output "subnets" {
  value = [for s in aws_subnet.public : s.id if s.map_public_ip_on_launch == false]
}
