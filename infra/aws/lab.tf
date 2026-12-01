# AWS Academy suele entregar este perfil y este rol ya configurados.
# En otras cuentas se asignan los nombres de recursos IAM existentes.
variable "instance_profile" {
  type    = string
  default = "LabInstanceProfile"
}
variable "lambda_role" {
  type    = string
  default = "LabRole"
}
variable "node_type" {
  type    = string
  default = "t3.medium"
}
