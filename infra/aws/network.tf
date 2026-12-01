resource "aws_vpc" "app" {
  cidr_block           = "10.76.0.0/16"
  enable_dns_hostnames = true
  enable_dns_support   = true
  tags                 = { Name = local.name }
}

resource "aws_subnet" "nodes" {
  count             = 2
  vpc_id            = aws_vpc.app.id
  availability_zone = data.aws_availability_zones.available.names[count.index]
  cidr_block        = cidrsubnet(aws_vpc.app.cidr_block, 8, count.index)
}

resource "aws_internet_gateway" "egress" { vpc_id = aws_vpc.app.id }
resource "aws_route_table" "egress" {
  vpc_id = aws_vpc.app.id
  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.egress.id
  }
}
resource "aws_route_table_association" "nodes" {
  count          = 2
  subnet_id      = aws_subnet.nodes[count.index].id
  route_table_id = aws_route_table.egress.id
}

# Las IPv4 públicas dan salida a ECR, SQS, SSM y repositorios de paquetes.
# Los únicos orígenes de entrada son otros grupos de seguridad de esta VPC.
resource "aws_security_group" "app" {
  for_each    = toset(["nodes", "lambda", "alb", "vpc-link"])
  name_prefix = "${local.name}-${each.key}-"
  vpc_id      = aws_vpc.app.id
}

resource "aws_vpc_security_group_egress_rule" "node_out" {
  security_group_id = aws_security_group.app["nodes"].id
  ip_protocol       = "-1"
  cidr_ipv4         = "0.0.0.0/0"
}

locals {
  hops = {
    gw_alb      = { from = "vpc-link", to = "alb", port = 80 }
    alb_gateway = { from = "alb", to = "nodes", port = 8080 }
    lambda_api  = { from = "lambda", to = "nodes", port = 8083 }
  }
}

resource "aws_vpc_security_group_ingress_rule" "hops" {
  for_each                     = local.hops
  security_group_id            = aws_security_group.app[each.value.to].id
  referenced_security_group_id = aws_security_group.app[each.value.from].id
  ip_protocol                  = "tcp"
  from_port                    = each.value.port
  to_port                      = each.value.port
}
resource "aws_vpc_security_group_egress_rule" "hops" {
  for_each                     = local.hops
  security_group_id            = aws_security_group.app[each.value.from].id
  referenced_security_group_id = aws_security_group.app[each.value.to].id
  ip_protocol                  = "tcp"
  from_port                    = each.value.port
  to_port                      = each.value.port
}

resource "aws_vpc_security_group_ingress_rule" "swarm" {
  for_each = {
    control  = { port = 2377, protocol = "tcp" }
    gossip   = { port = 7946, protocol = "tcp" }
    gossip_u = { port = 7946, protocol = "udp" }
    overlay  = { port = 4789, protocol = "udp" }
  }
  security_group_id            = aws_security_group.app["nodes"].id
  referenced_security_group_id = aws_security_group.app["nodes"].id
  from_port                    = each.value.port
  to_port                      = each.value.port
  ip_protocol                  = each.value.protocol
}

resource "aws_lb" "backend" {
  name               = local.name
  internal           = true
  load_balancer_type = "application"
  subnets            = aws_subnet.nodes[*].id
  security_groups    = [aws_security_group.app["alb"].id]
}
resource "aws_lb_target_group" "gateway" {
  name     = "${local.name}-gateway"
  port     = 8080
  protocol = "HTTP"
  vpc_id   = aws_vpc.app.id
  health_check {
    path                = "/healthz"
    healthy_threshold   = 2
    unhealthy_threshold = 3
    interval            = 15
  }
}
resource "aws_lb_target_group_attachment" "node" {
  for_each         = aws_instance.node
  target_group_arn = aws_lb_target_group.gateway.arn
  target_id        = each.value.id
}
resource "aws_lb_listener" "http" {
  load_balancer_arn = aws_lb.backend.arn
  port              = 80
  protocol          = "HTTP"
  default_action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.gateway.arn
  }
}

resource "aws_apigatewayv2_api" "public" {
  name          = local.name
  protocol_type = "HTTP"
}
resource "aws_apigatewayv2_vpc_link" "backend" {
  name               = local.name
  subnet_ids         = aws_subnet.nodes[*].id
  security_group_ids = [aws_security_group.app["vpc-link"].id]
}
resource "aws_apigatewayv2_integration" "backend" {
  api_id                 = aws_apigatewayv2_api.public.id
  integration_type       = "HTTP_PROXY"
  integration_method     = "ANY"
  integration_uri        = aws_lb_listener.http.arn
  connection_type        = "VPC_LINK"
  connection_id          = aws_apigatewayv2_vpc_link.backend.id
  payload_format_version = "1.0"
  request_parameters     = { "overwrite:path" = "$request.path" }
}
resource "aws_apigatewayv2_route" "api" {
  for_each  = toset(["GET /healthz", "ANY /api/{proxy+}"])
  api_id    = aws_apigatewayv2_api.public.id
  route_key = each.value
  target    = "integrations/${aws_apigatewayv2_integration.backend.id}"
}
resource "aws_cloudwatch_log_group" "api" {
  name              = "/eventpass/ep3/api"
  retention_in_days = 14
}
resource "aws_apigatewayv2_stage" "live" {
  api_id      = aws_apigatewayv2_api.public.id
  name        = "$default"
  auto_deploy = true
  default_route_settings {
    throttling_burst_limit = 100
    throttling_rate_limit  = 50
  }
  access_log_settings {
    destination_arn = aws_cloudwatch_log_group.api.arn
    format = jsonencode({
      id        = "$context.requestId", route = "$context.routeKey", status = "$context.status",
      latencyMs = "$context.responseLatency", integrationError = "$context.integrationErrorMessage"
    })
  }
}
