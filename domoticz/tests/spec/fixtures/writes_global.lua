-- Fixture de test du chargeur (voir harness_spec.lua) : script factice qui écrit une globale
-- implicite au chargement, comme le ferait un oubli de `local`. Ne se trouve pas sous
-- scripts/dzVents/ : jamais chargé par Domoticz.
leaked_global = 42

return {
  on = { system = { 'start' } },
  logging = { level = domoticz.LOG_DEBUG },
  execute = function() end,
}
