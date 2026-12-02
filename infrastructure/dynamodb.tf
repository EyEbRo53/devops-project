resource "aws_dynamodb_table" "urls" {
  name                        = var.table_name
  billing_mode                = "PAY_PER_REQUEST"
  hash_key                    = "shortCode"
  deletion_protection_enabled = true

  attribute {
    name = "shortCode"
    type = "S"
  }
}
