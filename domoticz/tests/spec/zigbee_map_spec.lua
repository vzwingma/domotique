-- Spécification de Zigbee_map.lua (génération de la page Custom Zigbee)
local fake   = require('fake_domoticz')
local loader = require('loader')
local support = require('spec_support')

local SCRIPT = 'Zigbee_map'
local VARS = { deconz_host = 'http://deconz.local:9102', deconz_apikey = 'SECRETKEY' }

local function run(trigger, vars, data)
  support.seedRandom()
  local script = loader.load(SCRIPT)
  local dz = fake.new{ script = script, variables = vars, data = data }
  script.execute(dz, trigger)
  return dz, script
end

describe('Zigbee_map.lua', function()
  before_each(function()
    os.remove('/tmp/zigbee_map_sensors.json')
    os.remove('/tmp/zigbee_map_lights.json')
  end)

  it('déclarations : timer quotidien, customEvent, deux callbacks', function()
    local script = loader.load(SCRIPT)
    assert.are.same({ 'at 13:55' }, script.on.timer)
    assert.are.same({ 'Zigbee Map Refresh' }, script.on.customEvents)
    assert.are.same({ 'zigbee_map_sensors', 'zigbee_map_lights', 'zigbee_map_topology' }, script.on.httpResponses)
  end)

  it('timer et bouton : appellent /sensors et /lights, uuid mémorisé', function()
    for _, trigger in ipairs({ fake.timer('at 13:55'), fake.customEvent('Zigbee Map Refresh', 'x') }) do
      local dz = run(trigger, VARS)
      local calls = dz.fake.calls.openURL
      assert.are.equal(3, #calls)
      assert.are.equal('http://deconz.local:9102/api/SECRETKEY/sensors', calls[1].url)
      assert.are.equal('zigbee_map_lights', calls[2].callback)
      assert.are.equal('http://deconz.local:9102/api/SECRETKEY/topology', calls[3].url)
      assert.is_true(support.isUuidShape(dz.data.corrId))
    end
  end)

  it('variables absentes : abandon sans appel', function()
    local dz = run(fake.timer('at 13:55'), {})
    assert.are.equal(0, #dz.fake.calls.openURL)
  end)

  it('une seule réponse : fichier écrit, pas de génération', function()
    local dz = run(fake.httpResponse{ callback = 'zigbee_map_sensors', statusCode = 200, data = '{}' }, VARS)
    assert.are.equal(0, #(dz.fake.calls.executeShellCommand or {}))
  end)

  it('les deux réponses : génération sans clé API dans la commande', function()
    local script = loader.load(SCRIPT)
    local dz = fake.new{ script = script, variables = VARS }
    script.execute(dz, fake.httpResponse{ callback = 'zigbee_map_sensors', statusCode = 200, data = '{}' })
    script.execute(dz, fake.httpResponse{ callback = 'zigbee_map_lights', statusCode = 200, data = '{}' })
    local cmds = dz.fake.calls.executeShellCommand
    assert.are.equal(1, #cmds)
    local cmd = cmds[1].command or cmds[1]
    assert.is_truthy(cmd:find('zigbee_map.py', 1, true))
    assert.is_truthy(cmd:find('--format fragment', 1, true))
    assert.is_nil(cmd:find('SECRETKEY', 1, true))
  end)

  it('topologie : ajoute --topologie à la commande ; 404 ignoré sans erreur', function()
    local script = loader.load(SCRIPT)
    local dz = fake.new{ script = script, variables = VARS }
    script.execute(dz, fake.httpResponse{ callback = 'zigbee_map_topology', statusCode = 404, data = '[]' })
    assert.are.equal(0, #(dz.fake.calls.executeShellCommand or {}))
    script.execute(dz, fake.httpResponse{ callback = 'zigbee_map_sensors', statusCode = 200, data = '{}' })
    script.execute(dz, fake.httpResponse{ callback = 'zigbee_map_lights', statusCode = 200, data = '{}' })
    local cmd = dz.fake.calls.executeShellCommand[1].command or dz.fake.calls.executeShellCommand[1]
    assert.is_nil(cmd:find('--topologie', 1, true))
    script.execute(dz, fake.httpResponse{ callback = 'zigbee_map_topology', statusCode = 200, data = '{"links":[]}' })
    local cmds = dz.fake.calls.executeShellCommand
    local dern = cmds[#cmds].command or cmds[#cmds]
    assert.is_truthy(dern:find('--topologie /tmp/zigbee_map_topology.json', 1, true))
    assert.is_nil(dern:find('SECRETKEY', 1, true))
  end)

  it('erreur HTTP : pas de génération', function()
    local dz = run(fake.httpResponse{ callback = 'zigbee_map_lights', statusCode = 500, data = '' }, VARS)
    assert.are.equal(0, #(dz.fake.calls.executeShellCommand or {}))
  end)
end)
