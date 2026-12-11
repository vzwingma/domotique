#!/usr/bin/env python3
"""Inventaire Zigbee : rapproche deCONZ et Domoticz par `uniqueid` (plan 017, T0.3).

Entrées (fichiers JSON, tous en lecture seule) :
  sensors  : export `probe_deconz.py` lancé avec KEEP_IDS=1 (deconz_sensors.json)
  lights   : idem (deconz_lights.json)
  devices  : réponse Domoticz  /json.htm?type=command&param=getdevices&filter=all&used=all
  plans    : réponse Domoticz  /json.htm?type=command&param=getplans

Sortie : un bloc Lua `ZIGBEE_DEVICES` à coller dans global_data.lua, et un rapport
(éléments sans correspondance, orphelins côté Domoticz) sur la sortie d'erreur.

Usage : python3 zigbee_inventory.py sensors.json lights.json devices.json plans.json
"""
import json
import re
import sys

IGNORED_TYPES = ("Daylight", "CLIPDaylightOffset", "Configuration tool")
TWIN = re.compile(r"^(Température|Humidité) - (.+)$")


def load(path):
    with open(path, encoding="utf-8") as f:
        return json.load(f)


def room_of(device, plans):
    """Pièce = premier plan hors « Appartement », sans le préfixe « Tech - »."""
    for plan_id in device.get("PlanIDs", []):
        name = plans.get(str(plan_id), "")
        if name and name != "Appartement":
            return name.replace("Tech - ", "", 1)
    return ""


def build(sensors, lights, devices, plans):
    by_id = {d["ID"]: d for d in devices if d.get("HardwareType") == "deCONZ plugin" and "ID" in d}
    entries = {}
    for source in (sensors, lights):
        for item in source.values():
            if item.get("type") in IGNORED_TYPES:
                continue
            entries[item["uniqueid"]] = item
    # Capteurs Aqara : un appareil physique (nwkaddress) = 3 entrées ; libellé « Temp+H - X »
    # tiré du jumeau « Température - X » ou « Humidité - X » de la même adresse.
    weather = {}
    for uid, item in entries.items():
        match = by_id.get(uid) and TWIN.match(by_id[uid]["Name"])
        if match and item.get("nwkaddress"):
            weather[item["nwkaddress"]] = (match.group(2), room_of(by_id[uid], plans))
    result, unmatched = {}, []
    for uid, item in sorted(entries.items(), key=lambda kv: kv[1]["name"]):
        dz = by_id.get(uid)
        if item.get("nwkaddress") in weather:
            piece, room = weather[item["nwkaddress"]]
            result[uid] = {"label": f"Temp+H - {piece}", "room": room or piece}
        elif dz is not None:
            result[uid] = {"label": dz["Name"], "room": room_of(dz, plans)}
        else:
            unmatched.append(f"{item['name']} ({uid})")
    known = set(entries)
    orphans = [
        f"idx {d['idx']} {d['Name']} ({d['ID']})"
        for d in devices
        if d.get("HardwareType") == "deCONZ plugin" and "ID" in d
        and d["ID"] not in known and not d["ID"].startswith(("GROUP_", "DeconzInfo"))
        and d["ID"] != "00:21:2e:ff:ff:06:4c:fd-01"
    ]
    return result, unmatched, orphans


def lua_string(text):
    return json.dumps(text, ensure_ascii=False)


def to_lua(result):
    lines = ["        ZIGBEE_DEVICES = {"]
    for uid, entry in result.items():
        lines.append(f"            [{lua_string(uid)}] = {{ label = {lua_string(entry['label'])}, room = {lua_string(entry['room'])} }},")
    lines.append("        },")
    return "\n".join(lines)


def main():
    if len(sys.argv) != 5:
        sys.exit(__doc__)
    sensors, lights, devices, plans = (load(p) for p in sys.argv[1:5])
    plan_names = {str(p["idx"]): p["Name"] for p in plans.get("result", [])}
    result, unmatched, orphans = build(sensors, lights, devices.get("result", []), plan_names)
    print(to_lua(result))
    print(f"\n{len(result)} éléments rapprochés.", file=sys.stderr)
    for title, rows in (("Sans correspondance dans Domoticz", unmatched), ("Orphelins côté Domoticz (plugin)", orphans)):
        print(f"{title} : {len(rows)}", file=sys.stderr)
        for row in rows:
            print(f"  - {row}", file=sys.stderr)


if __name__ == "__main__":
    main()
