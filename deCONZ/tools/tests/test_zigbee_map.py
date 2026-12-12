"""Tests de zigbee_map.py (stdlib) : python3 -I deCONZ/tools/tests/test_zigbee_map.py"""
import os
import sys
import tempfile
import unittest
from datetime import datetime, timedelta, timezone

sys.path.insert(0, os.path.join(os.path.dirname(__file__), ".."))
import zigbee_map as zm  # noqa: E402

MAINT = datetime(2026, 12, 12, 12, 0, tzinfo=timezone.utc)
INV = os.path.join(os.path.dirname(__file__), "data", "map_inventaire.lua")


def vu(minutes):
    return (MAINT - timedelta(minutes=minutes)).strftime("%Y-%m-%dT%H:%MZ")


def capteur(uid, typ, minutes, reachable=True, battery=80):
    return {"name": "x", "type": typ, "uniqueid": uid, "lastseen": vu(minutes),
            "config": {"reachable": reachable, "battery": battery}}


def lumiere(uid, minutes, reachable):
    return {"name": "L", "type": "Dimmable light", "uniqueid": uid, "lastseen": vu(minutes),
            "state": {"reachable": reachable}}


class CarteTest(unittest.TestCase):
    def setUp(self):
        self.inv, self.murales = zm.lire_inventaire(INV)
        self.sensors = {
            "1": capteur("aa-0402", "ZHATemperature", 5),
            "2": capteur("aa-0405", "ZHAHumidity", 5),
            "3": capteur("bb-0402", "ZHATemperature", 26 * 1440, reachable=False, battery=38),
            "4": capteur("cc-0006", "ZHAOpenClose", 60, battery=14),
            "5": capteur("dd-0006", "ZHAOpenClose", 3 * 1440),
            "6": capteur("zz-0001", "ZHATemperature", 5),                    # hors inventaire
            "7": {"name": "Daylight", "type": "Daylight", "uniqueid": "dl"},
            "8": capteur("gg-01", "ZHATemperature", 99999),                  # ignore
        }
        self.lights = {"9": lumiere("ee-0b", 40 * 60, False), "10": lumiere("ff-0b", 40 * 60, False)}

    def carte(self):
        pieces = zm.construire(self.sensors, self.lights, self.inv, self.murales, MAINT)
        return {a["label"]: a for p in pieces for a in p["appareils"]}, pieces

    def test_inventaire_lu_depuis_lua(self):
        self.assertEqual(self.inv["aa-0402"]["room"], "Cuisine")
        self.assertTrue(self.inv["gg-01"]["ignore"])
        self.assertEqual(self.murales, {"ee-0b"})

    def test_etats(self):
        a, _ = self.carte()
        self.assertEqual(a["Temp+H - Cuisine"]["etat"], "ok")
        self.assertEqual(a["Temp+H - Chambre Bébé"]["etat"], "bad")
        self.assertEqual(a["Fenêtre bébé"]["etat"], "warn")
        self.assertEqual(a["Porte"]["etat"], "ok")           # contact : seuil 7 j
        self.assertEqual(a["Lumière Cuisine"]["etat"], "inconnu")   # murale
        self.assertEqual(a["Lumière Bébé"]["etat"], "bad")

    def test_ignores_et_hors_inventaire(self):
        a, pieces = self.carte()
        self.assertNotIn("Ancien truc", a)
        self.assertNotIn("Daylight", a)
        self.assertIn("x (hors inventaire)", a)
        self.assertEqual(pieces[-1]["nom"], zm.SANS_PIECE)   # « Non classé » en dernier

    def test_regroupement_par_libelle(self):
        a, _ = self.carte()
        self.assertEqual(sum(1 for k in a if k == "Temp+H - Cuisine"), 1)

    def test_sorties_sans_secret_ni_identifiant(self):
        _, pieces = self.carte()
        for sortie in (zm.vers_mermaid(pieces, "t"), zm.vers_html(pieces, "t")):
            for interdit in ("aa-0402", "bb-0402", "ee-0b", "SECRET"):
                self.assertNotIn(interdit, sortie)
        h = zm.vers_html(pieces, "t")
        self.assertIn("Problèmes seulement", h)
        self.assertNotIn("http", h)    # autonome : aucun CDN

    def test_fragment_custom_domoticz(self):
        _, pieces = self.carte()
        f = zm.vers_html(pieces, "t", fragment=True)
        self.assertNotIn("<html", f)
        self.assertNotIn("<body", f)
        self.assertIn("customevent", f)
        self.assertIn('id="zmaj"', f)
        self.assertNotIn('id="zmaj"', zm.vers_html(pieces, "t"))

    def test_mermaid_structure(self):
        _, pieces = self.carte()
        m = zm.vers_mermaid(pieces, "t")
        self.assertIn("flowchart TB", m)
        self.assertIn('subgraph P0["Chambre Bébé"]', m)
        self.assertIn(":::bad", m)

    def test_main_ecrit_les_fichiers(self):
        import json
        with tempfile.TemporaryDirectory() as d:
            for nom, data in (("s.json", self.sensors), ("l.json", self.lights)):
                json.dump(data, open(os.path.join(d, nom), "w"))
            zm.main(["--sensors", os.path.join(d, "s.json"), "--lights", os.path.join(d, "l.json"),
                     "--inventaire", INV, "--sortie", os.path.join(d, "carte")])
            self.assertTrue(os.path.getsize(os.path.join(d, "carte.html")) > 500)
            self.assertTrue(os.path.getsize(os.path.join(d, "carte.mmd")) > 100)


if __name__ == "__main__":
    unittest.main()
