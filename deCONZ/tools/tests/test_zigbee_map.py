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

    def topologie(self):
        return zm.liens_depuis({"links": [
            {"source": "00:21:2e:ff:ff:06:4c:fd", "target": "FF", "lqi": 200, "relation": "sibling"},
            {"source": "ff", "target": "00:21:2E:FF:FF:06:4C:FD", "lqi": 210, "relation": "sibling"},
            {"source": "ff", "target": "bb", "lqi": 255, "relation": "child"},
            {"source": "00:21:2e:ff:ff:06:4c:fd", "target": "aa", "lqi": 193, "relation": "child"},
            {"source": "ff", "target": "inconnu-x", "lqi": 40, "relation": "sibling"},
            {"source": "casse"},
        ]})

    def test_liens_invalides_ignores_et_adresses_normalisees(self):
        self.assertEqual(len(self.topologie()), 5)
        self.assertEqual(self.topologie()[0]["target"], "ff")

    def test_graphe_noeuds_aretes_et_coordinateur(self):
        _, pieces = self.carte()
        noeuds, aretes = zm.construire_graphe(pieces, self.topologie())
        self.assertEqual(noeuds["ConBee III"]["role"], "coordinateur")
        self.assertEqual(noeuds["Lumière Bébé"]["role"], "routeur")
        paire = [a for a in aretes if {a["a"], a["b"]} == {"ConBee III", "Lumière Bébé"}]
        self.assertEqual(len(paire), 1)                      # deux sens fusionnés en une arête
        self.assertEqual(paire[0]["lqi"], 210)               # meilleur sens
        parent = [a for a in aretes if a["parent"]]
        self.assertEqual({a["parent"] for a in parent}, {"Lumière Bébé", "ConBee III"})
        self.assertTrue(noeuds["Temp+H - Cuisine"]["observe"])
        self.assertFalse(noeuds["Porte"]["observe"])         # absent du maillage

    def test_lien_faible_et_inconnu(self):
        _, pieces = self.carte()
        noeuds, aretes = zm.construire_graphe(pieces, self.topologie())
        faibles = [a for a in aretes if a["faible"]]
        self.assertEqual(len(faibles), 1)
        self.assertIn("Appareil inconnu 1", noeuds)
        self.assertEqual(zm.meilleur_lien(noeuds, aretes)["Appareil inconnu 1"], 40)

    def test_svg_et_technique_sans_adresse_ni_script(self):
        _, pieces = self.carte()
        noeuds, aretes = zm.construire_graphe(pieces, self.topologie())
        page = zm.vers_html_technique(noeuds, aretes, "t")
        frag = zm.vers_html_technique(noeuds, aretes, "t", fragment=True)
        for sortie in (page, frag):
            self.assertIn("<svg", sortie)
            self.assertIn("stroke-dasharray", sortie)          # pièces en pointillé
            self.assertNotIn("<script", sortie)
            for interdit in ("00:21", "inconnu-x", "aa-0402"):
                self.assertNotIn(interdit, sortie)
        self.assertNotIn("<html", frag)
        self.assertIn("LQI 40", page)                          # lien faible annoté
        self.assertIn("-.->", zm.aretes_mermaid(noeuds, aretes))

    def test_surbrillance_css_pur(self):
        _, pieces = self.carte()
        noeuds, aretes = zm.construire_graphe(pieces, self.topologie())
        page = zm.vers_html_technique(noeuds, aretes, "t")
        self.assertIn(".zmaillage:has(", page)
        self.assertIn('id="zn0"', page)
        self.assertNotIn("<script", page)

    def test_main_ecrit_technique(self):
        import json
        with tempfile.TemporaryDirectory() as d:
            for nom, data in (("s.json", self.sensors), ("l.json", self.lights),
                              ("t.json", {"links": [{"source": "ff", "target": "aa", "lqi": 120, "relation": "child"}]})):
                with open(os.path.join(d, nom), "w") as f:
                    json.dump(data, f)
            base = [ "--sensors", os.path.join(d, "s.json"), "--lights", os.path.join(d, "l.json"),
                     "--inventaire", INV, "--topologie", os.path.join(d, "t.json")]
            zm.main(base + ["--sortie", os.path.join(d, "carte")])
            self.assertTrue(os.path.exists(os.path.join(d, "carte-technique.html")))
            self.assertTrue(os.path.exists(os.path.join(d, "carte-liens.mmd")))
            zm.main(base + ["--format", "fragment", "--sortie", os.path.join(d, "ZigbeeMap")])
            self.assertTrue(os.path.exists(os.path.join(d, "ZigbeeMapTechnique.html")))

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
