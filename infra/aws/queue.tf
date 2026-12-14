resource "aws_sqs_queue" "failed" {
  name                      = "${local.name}-dlq"
  message_retention_seconds = 1209600
  sqs_managed_sse_enabled   = true
}
resource "aws_sqs_queue" "orders" {
  name                       = "${local.name}-compras"
  visibility_timeout_seconds = 210
  message_retention_seconds  = 345600
  sqs_managed_sse_enabled    = true
  redrive_policy = jsonencode({
    deadLetterTargetArn = aws_sqs_queue.failed.arn
    maxReceiveCount     = 5
  })
}

resource "aws_cloudwatch_log_group" "processor" {
  name              = "/aws/lambda/${local.name}-procesador"
  retention_in_days = 14
}
resource "aws_lambda_function" "processor" {
  function_name     = "${local.name}-procesador"
  role              = "arn:${data.aws_partition.current.partition}:iam::${data.aws_caller_identity.current.account_id}:role/${var.lambda_role}"
  s3_bucket         = var.artifact_bucket
  s3_key            = var.lambda_key
  s3_object_version = var.lambda_version
  runtime           = "java21"
  handler           = "com.preventa.lambda.CompraHandler::handleRequest"
  memory_size       = 512
  timeout           = 30
  environment {
    variables = {
      ORDENES_URL  = "http://${aws_instance.node["manager"].private_ip}:8083"
      INTERNAL_KEY = random_password.app["internal"].result
    }
  }
  depends_on = [aws_cloudwatch_log_group.processor]
  vpc_config {
    subnet_ids         = aws_subnet.nodes[*].id
    security_group_ids = [aws_security_group.app["lambda"].id]
  }
}
resource "aws_lambda_event_source_mapping" "orders" {
  event_source_arn        = aws_sqs_queue.orders.arn
  function_name           = aws_lambda_function.processor.arn
  enabled                 = true
  batch_size              = 1
  function_response_types = ["ReportBatchItemFailures"]
}
