-- Zigbee_health.lua : appels deCONZ, règles d'alerte (injoignable, muet, batterie), libellés Domoticz.
-- Les horodatages `lastseen` sont calculés par rapport à l'heure réelle (le script lit os.time/os.date).
local loader = require('loader')
local fake = require('fake_domoticz')
local support = require('spec_support')

local SCRIPT = 'Zigbee_health'
local UID_TEMP, UID_HUM, UID_PRESS = '00:15:8d:00:07:05:02:c8-01-0402', '00:15:8d:00:07:05:02:c8-01-0405', '00:15:8d:00:07:05:02:c8-01-0403'
local UID_PORTE = '00:15:8d:00:06:c3:cb:a4-01-0006'
local UID_LUM_CUISINE = '00:17:88:01:09:ad:6a:62-0b'
local UID_LUM_BEBE = '00:17:88:01:0b:1d:30:2f-0b'

--- Horodatage deCONZ UTC d'il y a `minutes` minutes.
local function vuIlYa(minutes)
  return os.date('!%Y-%m-%dT%H:%MZ', os.time() - minutes * 60)
end

local function capteur(uid, type_, minutes, opts)
  opts = opts or {}
  return { name = 'Capteur', type = type_, uniqueid = uid, lastseen = vuIlYa(minutes),
           config = { reachable = opts.reachable ~= false, battery = opts.battery or 100 } }
end

local function lumiere(uid, minutes, reachable)
  return { name = 'Lumière', type = 'Color temperature light', uniqueid = uid, lastseen = vuIlYa(minutes),
           state = { reachable = reachable } }
end

local function run(trigger, vars)
  support.seedRandom()
  local script = loader.load(SCRIPT)
  local dz = fake.new{ script = script, variables = vars }
  script.execute(dz, trigger)
  return dz
end

local VARS = { deconz_host = 'http://deconz.local:9102', deconz_apikey = 'SECRETKEY' }

local function reponse(callback, json, status)
  return fake.httpResponse{ callback = callback, statusCode = status or 200, json = json,
                            headers = { ['X-CorrId'] = 'corr-1' } }
end

describe('Zigbee_health.lua', function()

  describe('déclenchement', function()
    it('timer : appelle /sensors et /lights avec le même uuid', function()
      local dz = run(fake.timer('at 13:50'), VARS)
      local calls = dz.fake.calls.openURL
      assert.are.equal(3, #calls)
      assert.are.equal('http://deconz.local:9102/api/SECRETKEY/topology', calls[3].url)
      assert.are.equal('zigbee_topology_response', calls[3].callback)
      assert.are.equal('http://deconz.local:9102/api/SECRETKEY/sensors', calls[1].url)
      assert.are.equal('zigbee_sensors_response', calls[1].callback)
      assert.are.equal('http://deconz.local:9102/api/SECRETKEY/lights', calls[2].url)
      assert.are.equal('zigbee_lights_response', calls[2].callback)
      assert.are.equal(calls[1].headers['X-CorrId'], calls[2].headers['X-CorrId'])
      assert.is_true(support.isUuidShape(calls[1].headers['X-CorrId']))
    end)

    it('timer : mémorise l\'uuid dans data (relu à la réponse)', function()
      local dz = run(fake.timer('at 13:50'), VARS)
      assert.are.equal(dz.fake.calls.openURL[1].headers['X-CorrId'], dz.data.corrId)
    end)

    it('customEvent à la demande : mêmes appels', function()
      local dz = run(fake.customEvent('Zigbee Health Refresh', 'x'), VARS)
      assert.are.equal(3, #dz.fake.calls.openURL)
    end)

    it('variables absentes : aucun appel, erreur journalisée sans la clé', function()
      local dz = run(fake.timer('at 13:50'), {})
      assert.are.equal(0, #dz.fake.calls.openURL)
      assert.is_true(#dz.fake.calls.log >= 1)
    end)

    it('la clé API n\'apparaît dans aucun log', function()
      local dz = run(fake.timer('at 13:50'), VARS)
      for _, entry in ipairs(dz.fake.calls.log) do
        assert.is_nil(entry.message:find('SECRETKEY', 1, true))
      end
    end)
  end)

  describe('réponse capteurs', function()
    local function notifications(json, status)
      local dz = run(reponse('zigbee_sensors_response', json, status), VARS)
      return dz.fake.calls.notify, dz
    end

    it('tout va bien : aucune notification', function()
      local notes = notifications({ ['1'] = capteur(UID_TEMP, 'ZHATemperature', 30), ['2'] = capteur(UID_PORTE, 'ZHAOpenClose', 600) })
      assert.are.equal(0, #notes)
    end)

    it('capteur injoignable : libellé Domoticz et pièce, durée lisible', function()
      local notes = notifications({ ['1'] = capteur(UID_TEMP, 'ZHATemperature', 26 * 1440, { reachable = false, battery = 38 }) })
      assert.are.equal(1, #notes)
      assert.is_truthy(notes[1].message:find('Temp+H - Chambre Bébé (Chambre Bébé)', 1, true))
      assert.is_truthy(notes[1].message:find('injoignable (vu il y a 26 j)', 1, true))
      assert.is_nil(notes[1].message:find('batterie', 1, true), '38 % est au-dessus du seuil de 20 %')
    end)

    it('les trois entrées d\'un même appareil donnent une seule ligne et un seul texte par anomalie', function()
      local notes = notifications({
        ['1'] = capteur(UID_TEMP, 'ZHATemperature', 10, { battery = 12 }),
        ['2'] = capteur(UID_HUM, 'ZHAHumidity', 10, { battery = 12 }),
        ['3'] = capteur(UID_PRESS, 'ZHAPressure', 10, { battery = 12 }),
      })
      assert.are.equal(1, #notes)
      assert.is_truthy(notes[1].message:find('1 appareil(s)', 1, true))
      local _, n = notes[1].message:gsub('batterie 12 %%', '')
      assert.are.equal(1, n)
    end)

    it('seuil de batterie : 20 % n\'alerte pas, 19 % alerte', function()
      assert.are.equal(0, #notifications({ ['1'] = capteur(UID_TEMP, 'ZHATemperature', 10, { battery = 20 }) }))
      assert.are.equal(1, #notifications({ ['1'] = capteur(UID_TEMP, 'ZHATemperature', 10, { battery = 19 }) }))
    end)

    it('capteur périodique muet au-delà de 24 h, pas avant', function()
      assert.are.equal(0, #notifications({ ['1'] = capteur(UID_TEMP, 'ZHATemperature', 1440) }))
      local notes = notifications({ ['1'] = capteur(UID_TEMP, 'ZHATemperature', 1441) })
      assert.are.equal(1, #notes)
      assert.is_truthy(notes[1].message:find('muet depuis 24 h', 1, true))
    end)

    it('contact : seuil long de 7 jours', function()
      assert.are.equal(0, #notifications({ ['1'] = capteur(UID_PORTE, 'ZHAOpenClose', 5 * 1440) }))
      assert.are.equal(1, #notifications({ ['1'] = capteur(UID_PORTE, 'ZHAOpenClose', 8 * 1440) }))
    end)

    it('entrées internes ignorées (Daylight, CLIP, coordinateur)', function()
      local notes = notifications({
        ['1'] = { name = 'Daylight', type = 'Daylight', uniqueid = 'x' },
        ['2'] = { name = 'Offset', type = 'CLIPDaylightOffset', uniqueid = 'y', config = { reachable = false } },
      })
      assert.are.equal(0, #notes)
    end)

    it('appareil hors inventaire : signalé avec son nom deCONZ', function()
      local notes = notifications({ ['1'] = capteur('inconnu-01', 'ZHATemperature', 10, { battery = 5 }) })
      assert.are.equal(1, #notes)
      assert.is_truthy(notes[1].message:find('Capteur (hors inventaire)', 1, true))
    end)

    it('entrée marquée ignore : jamais signalée', function()
      local script = loader.load(SCRIPT)
      local dz = fake.new{ script = script, variables = VARS }
      dz.helpers.ZIGBEE_DEVICES[UID_TEMP].ignore = true
      script.execute(dz, reponse('zigbee_sensors_response', { ['1'] = capteur(UID_TEMP, 'ZHATemperature', 10, { reachable = false }) }))
      assert.are.equal(0, #dz.fake.calls.notify)
    end)

    it('lastseen absent ou illisible : pas de faux « muet »', function()
      local sans = capteur(UID_TEMP, 'ZHATemperature', 10); sans.lastseen = nil
      local illisible = capteur(UID_TEMP, 'ZHATemperature', 10); illisible.lastseen = 'hier'
      assert.are.equal(0, #notifications({ ['1'] = sans }))
      assert.are.equal(0, #notifications({ ['1'] = illisible }))
    end)

    it('statut HTTP en erreur : abandon sans notification', function()
      local notes, dz = notifications({}, 500)
      assert.are.equal(0, #notes)
      assert.is_true(#dz.fake.calls.log >= 1)
    end)

    it('réponse sans JSON : abandon sans notification', function()
      local dz = run(fake.httpResponse{ callback = 'zigbee_sensors_response', statusCode = 200,
                                        headers = { ['X-CorrId'] = 'c' } }, VARS)
      assert.are.equal(0, #dz.fake.calls.notify)
    end)
  end)

  describe('corrId des réponses', function()
    it('journalise l\'uuid mémorisé, pas n/a', function()
      support.seedRandom()
      local script = loader.load(SCRIPT)
      local dz = fake.new{ script = script, variables = VARS, data = { corrId = 'abc-123' } }
      script.execute(dz, fake.httpResponse{ callback = 'zigbee_sensors_response', statusCode = 500 })
      local ok = false
      for _, l in ipairs(dz.fake.calls.log) do
        if l.message:find('[abc-123]', 1, true) then ok = true end
        assert.is_nil(l.message:find('n/a', 1, true))
      end
      assert.is_true(ok)
    end)
  end)

  describe('réponse lumières', function()
    local function notifications(json)
      return run(reponse('zigbee_lights_response', json), VARS).fake.calls.notify
    end

    it('lumière coupée depuis moins de 24 h : pas d\'alerte (interrupteur mural)', function()
      assert.are.equal(0, #notifications({ ['3'] = lumiere(UID_LUM_CUISINE, 20 * 60, false) }))
    end)

    it('lumière murale hors réseau depuis plus de 24 h : pas d\'alerte', function()
      assert.are.equal(0, #notifications({ ['3'] = lumiere(UID_LUM_CUISINE, 30 * 60, false) }))
    end)

    it('lumière non murale hors réseau depuis plus de 24 h : alerte', function()
      local notes = notifications({ ['3'] = lumiere(UID_LUM_BEBE, 30 * 60, false) })
      assert.are.equal(1, #notes)
      assert.is_truthy(notes[1].message:find('hors réseau depuis 30 h', 1, true))
    end)

    it('lumière joignable : rien', function()
      assert.are.equal(0, #notifications({ ['3'] = lumiere(UID_LUM_CUISINE, 5, true) }))
    end)
  end)

  describe('réponse maillage (/topology)', function()
    local COORD = '00:21:2e:ff:ff:06:4c:fd'
    local BEBE, VEILLEUSE = '00:17:88:01:0b:1d:30:2f', '54:ef:44:10:00:21:2e:b6'
    local function lien(src, dst, lqi) return { source = src, target = dst, lqi = lqi, relation = 'sibling' } end
    local function notifications(json, status)
      local dz = run(fake.httpResponse{ callback = 'zigbee_topology_response', statusCode = status or 200, json = json,
                                        data = '' }, VARS)
      return dz.fake.calls.notify, dz
    end

    it('meilleur lien sous 100 : appareil signalé avec son libellé', function()
      local notes = notifications({ links = { lien(VEILLEUSE, BEBE, 54), lien(BEBE, VEILLEUSE, 60) } })
      assert.are.equal(1, #notes)
      assert.is_truthy(notes[1].message:find('Prise Veilleuse Bébé (Chambre Bébé)', 1, true))
      assert.is_truthy(notes[1].message:find('maillage faible (meilleur LQI 60)', 1, true))   -- meilleur des deux sens
    end)

    it('un lien faible mais un bon lien par ailleurs (dans l\'autre sens) : pas d\'alerte', function()
      assert.are.equal(0, #notifications({ links = { lien(VEILLEUSE, BEBE, 54), lien(COORD, VEILLEUSE, 163), lien(COORD, BEBE, 203) } }))
    end)

    it('coordinateur et appareils hors inventaire ignorés', function()
      assert.are.equal(0, #notifications({ links = { lien(COORD, '00:11:22:33:44:55:66:77', 10) } }))
    end)

    it('endpoint absent (404) : ignoré sans notification', function()
      local notes, dz = notifications({}, 404)
      assert.are.equal(0, #notes)
      assert.is_true(#dz.fake.calls.log >= 1)
    end)

    it('aucun lien : rien', function()
      assert.are.equal(0, #notifications({ links = {} }))
    end)
  end)

  describe('inventaire ZIGBEE_DEVICES', function()
    it('chaque entrée a un libellé et une pièce non vides', function()
      local dz = fake.new{}
      local n = 0
      for uid, entry in pairs(dz.helpers.ZIGBEE_DEVICES) do
        n = n + 1
        assert.is_true(type(entry.label) == 'string' and entry.label ~= '', uid)
        assert.is_true(type(entry.room) == 'string' and entry.room ~= '', uid)
      end
      assert.are.equal(27, n)
    end)
  end)

  it('logging ne contient que level et marker', function()
    local keys = {}
    for key in pairs(loader.load(SCRIPT).logging) do keys[#keys + 1] = key end
    table.sort(keys)
    assert.are.same({ 'level', 'marker' }, keys)
  end)
end)
