-- Device_Presence_Domicile.lua : passage Absents / retour Présents sur l'événement `Presence Domicile`,
-- y compris quand le device Présence est absent (aucune erreur Lua, LOG_ERROR).
local loader = require('loader')
local fake = require('fake_domoticz')
local support = require('spec_support')

local UUID = 'bc10a3e7-b9c1-45ae-b968-f582b2a115fc'

local function run(presenceSpec, presenceTels)
  local script = loader.load('Device_Presence_Domicile')
  local dz = fake.new{ script = script }
  if presenceSpec then dz.fake.addDevice(dz.helpers.DEVICE_PRESENCE, presenceSpec) end
  script.execute(dz, fake.customEvent('Presence Domicile', { data = presenceTels, uuid = UUID }))
  return dz
end

local function setLevels(dz)
  local found = {}
  for _, command in ipairs(dz.fake.calls.commands) do
    if command.command == 'setLevel' then found[#found + 1] = command end
  end
  return found
end

describe('Device_Presence_Domicile.lua — événement Presence Domicile', function()

  it('présents et plus aucun téléphone : passage en Absents', function()
    local dz = run({ levelName = 'Présents' }, false)
    local calls = setLevels(dz)
    assert.are.equal(1, #calls)
    assert.are.equal('Absents', calls[1].args[1])
  end)

  it('absents et un téléphone revenu : retour au niveau précédent', function()
    local dz = run({ levelName = 'Absents', lastLevel = 10 }, true)
    local calls = setLevels(dz)
    assert.are.equal(1, #calls)
    assert.are.equal(10, calls[1].args[1])
  end)

  it('pas de changement si l\'état est déjà cohérent', function()
    assert.are.equal(0, #setLevels(run({ levelName = 'Présents' }, true)))
    assert.are.equal(0, #setLevels(run({ levelName = 'Absents' }, false)))
  end)

  for _, presenceTels in ipairs({ false, true }) do
    it('device Présence absent (téléphones=' .. tostring(presenceTels) .. ') : aucune commande, LOG_ERROR avec uuid', function()
      local dz = run(nil, presenceTels)
      assert.are.equal(0, #dz.fake.calls.commands)
      local found = false
      for _, entry in ipairs(support.logsAtLevel(dz, dz.LOG_ERROR)) do
        if entry.message:find(UUID, 1, true) then found = true end
      end
      assert.is_true(found, 'LOG_ERROR portant l\'uuid attendu')
    end)
  end
end)
