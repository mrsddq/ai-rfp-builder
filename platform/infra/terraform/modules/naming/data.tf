data "external" "invalid_entity" {
  count   = contains(local.valid_entities, local.entity) == true ? 0 : 1
  program = ["sh", "echo 'Invalid Entity.' && exit -1"]
}

data "external" "invalid_env" {
  count   = contains(local.valid_envs, local.env) == true ? 0 : 1
  program = ["sh", "echo 'Invalid Env provided.' && exit -1"]
}
