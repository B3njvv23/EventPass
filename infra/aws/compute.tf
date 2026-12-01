resource "aws_instance" "node" {
  for_each                    = { manager = 0, worker = 1 }
  ami                         = nonsensitive(data.aws_ssm_parameter.ami.value)
  instance_type               = var.node_type
  subnet_id                   = aws_subnet.nodes[each.value].id
  associate_public_ip_address = true
  vpc_security_group_ids      = [aws_security_group.app["nodes"].id]
  iam_instance_profile        = var.instance_profile
  tags                        = { Name = "${local.name}-${each.key}" }
  metadata_options {
    http_tokens                 = "required"
    http_put_response_hop_limit = 2
  }
  root_block_device {
    volume_type = "gp3"
    volume_size = 32
    encrypted   = true
  }
  # Una publicación de la AMI no debe reconstruir el clúster con cada release.
  lifecycle { ignore_changes = [ami] }
  depends_on = [aws_route_table_association.nodes]
}

resource "aws_ebs_volume" "mysql" {
  availability_zone = aws_subnet.nodes[0].availability_zone
  size              = 32
  type              = "gp3"
  encrypted         = true
  final_snapshot    = true
  tags              = { Name = "${local.name}-mysql" }
}

resource "aws_volume_attachment" "mysql" {
  device_name                    = "/dev/sdf"
  volume_id                      = aws_ebs_volume.mysql.id
  instance_id                    = aws_instance.node["manager"].id
  stop_instance_before_detaching = true
}
