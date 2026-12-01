-- JoursFeries_API.lua : déclenchement du chargement (B6 : le timer quotidien n'agit que le 1er du mois).
local loader = require('loader')
local fake = require('fake_domoticz')
local support = require('spec_support')

local function run(day, trigger)
  support.seedRandom()
  local script = loader.load('JoursFeries_API')
  local dz = fake.new{ script = script }
  dz.fake.setTime{ year = 2026, month = 3, day = day }
  script.execute(dz, trigger)
  return dz
end

describe('JoursFeries_API.lua', function()

  it('timer le 1er du mois : appelle l\'API de l\'année courante avec un uuid v4', function()
    local dz = run(1, fake.timer('at 00:05'))
    local calls = dz.fake.calls.openURL
    assert.are.equal(1, #calls)
    assert.is_truthy(calls[1].url:find('2026.json', 1, true))
    assert.are.equal('jours_feries_response', calls[1].callback)
    assert.is_true(support.isUuidShape(calls[1].headers['X-CorrId']))
  end)

  for _, day in ipairs({ 2, 15, 31 }) do
    it('timer le ' .. day .. ' du mois : aucun appel', function()
      local dz = run(day, fake.timer('at 00:05'))
      assert.are.equal(0, #dz.fake.calls.openURL)
    end)
  end

  it('customEvent JoursFeries Refresh : appel quel que soit le jour', function()
    local dz = run(15, fake.customEvent('JoursFeries Refresh', 'x'))
    assert.are.equal(1, #dz.fake.calls.openURL)
  end)

  it('logging ne contient que level et marker', function()
    local keys = {}
    for key in pairs(loader.load('JoursFeries_API').logging) do keys[#keys + 1] = key end
    table.sort(keys)
    assert.are.same({ 'level', 'marker' }, keys)
  end)
end)
