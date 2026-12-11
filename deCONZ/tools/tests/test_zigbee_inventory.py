"""Tests de zigbee_inventory.py (stdlib uniquement) : python3 -I deCONZ/tools/tests/test_zigbee_inventory.py"""
import os
import sys
import unittest

sys.path.insert(0, os.path.join(os.path.dirname(__file__), ".."))
import zigbee_inventory as inv  # noqa: E402

PLANS = {"2": "Cuisine", "13": "Tech - Cuisine", "6": "Chambre Bébé", "10": "Tech - Chambre Bébé", "14": "Appartement"}


def dz(idx, name, uid, plans, hw="deCONZ plugin"):
    return {"idx": str(idx), "Name": name, "ID": uid, "HardwareType": hw, "PlanIDs": plans}


class InventoryTest(unittest.TestCase):
    def setUp(self):
        self.sensors = {
            "1": {"name": "Capteur Cuisine", "type": "ZHATemperature", "uniqueid": "aa-0402", "nwkaddress": "0x1"},
            "2": {"name": "Capteur Cuisine", "type": "ZHAPressure", "uniqueid": "aa-0403", "nwkaddress": "0x1"},
            "3": {"name": "Daylight", "type": "Daylight", "uniqueid": "dd"},
            "4": {"name": "Ouverture porte", "type": "ZHAOpenClose", "uniqueid": "bb-0006", "nwkaddress": "0x2"},
        }
        self.lights = {"5": {"name": "Lumière", "type": "Dimmable light", "uniqueid": "cc-0b", "nwkaddress": "0x3"}}
        self.devices = [
            dz(1, "Température - Cuisine", "aa-0402", [13, 14]),
            dz(2, "Pression - Mauvais Nom", "aa-0403", []),   # libellé erroné côté Domoticz
            dz(3, "Porte", "bb-0006", [6, 14]),
            dz(4, "Lumière Bébé", "cc-0b", [6, 14]),
            dz(5, "Ancien interrupteur", "orph-1", []),        # orphelin
            dz(6, "Groupe", "GROUP_Tout", []),                 # groupe ignoré
        ]

    def test_aqara_partage_le_libelle_temp_h_et_la_piece_du_jumeau(self):
        result, unmatched, orphans = inv.build(self.sensors, self.lights, self.devices, PLANS)
        self.assertEqual(result["aa-0402"], {"label": "Temp+H - Cuisine", "room": "Cuisine"})
        self.assertEqual(result["aa-0403"], {"label": "Temp+H - Cuisine", "room": "Cuisine"})

    def test_piece_depuis_les_plans_hors_appartement(self):
        result, _, _ = inv.build(self.sensors, self.lights, self.devices, PLANS)
        self.assertEqual(result["bb-0006"], {"label": "Porte", "room": "Chambre Bébé"})

    def test_entrees_internes_ignorees_et_orphelins_signales(self):
        result, unmatched, orphans = inv.build(self.sensors, self.lights, self.devices, PLANS)
        self.assertNotIn("dd", result)
        self.assertEqual(unmatched, [])
        self.assertEqual(len(orphans), 1)
        self.assertIn("orph-1", orphans[0])

    def test_element_sans_correspondance(self):
        _, unmatched, _ = inv.build(self.sensors, self.lights, self.devices[:3], PLANS)
        self.assertEqual(len(unmatched), 1)
        self.assertIn("cc-0b", unmatched[0])

    def test_sortie_lua_echappe_les_guillemets(self):
        out = inv.to_lua({"u": {"label": 'a"b', "room": "r"}})
        self.assertIn('label = "a\\"b"', out)


if __name__ == "__main__":
    unittest.main()
