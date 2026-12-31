# Protocole UDP JSON — RC Bridge (`127.0.0.1:5005`)

## 1. Transport
- **Protocole** : UDP unicast (IPv4)
- **Adresse cible** : `127.0.0.1`
- **Port cible** : `5005`
- **Encodage** : JSON UTF-8, un datagramme par mise à jour (`EV_SYN`, changement de bouton `EV_KEY`, ou changement d'état de connexion).

## 2. Format des messages JSON

```json
{
  "v": 1,
  "ts_ms": 1735460400123,
  "seq": 42,
  "device": {
    "serial": "SERIAL_EXEMPLE_01",
    "model": "DJI_RC_Plus",
    "profile": "DJI_RC_Plus (SERIAL_EXEMPLE_01)"
  },
  "connected": true,
  "axes": {
    "yaw": {"raw": 0, "norm": 0.0},
    "throttle": {"raw": 16384, "norm": -0.500015},
    "roll": {"raw": -32768, "norm": -1.0},
    "pitch": {"raw": 0, "norm": 0.0},
    "gimbal_wheel": {"raw": 0, "norm": 0.0},
    "zoom_wheel": {"raw": 0, "norm": 0.0}
  },
  "raw_axes": {
    "ABS_X": 0,
    "ABS_Y": 16384,
    "ABS_RX": -32768,
    "ABS_RY": 0
  },
  "buttons": {
    "rth": false,
    "pause": false,
    "photo": false,
    "rec": false,
    "mode_switch": false,
    "c1": false,
    "c2": false,
    "c3": false,
    "fn": false
  },
  "raw_events": [
    {
      "device": "/dev/input/event4",
      "source": "gpio-keys",
      "type": "EV_KEY",
      "code": "KEY_F1",
      "value": "DOWN"
    }
  ]
}
```

## 3. Champs

| Champ | Type | Description |
|---|---|---|
| `v` | `int` | Version du protocole (`1`). |
| `ts_ms` | `int` | Horodatage UNIX en millisecondes à l'émission. |
| `seq` | `int` | Numéro de séquence strictement croissant. |
| `device.serial` | `string` | Numéro de série ADB de la radiocommande. |
| `device.model` | `string` | Modèle détecté (`DJI_RC_Plus`, etc.). |
| `device.profile` | `string` | Nom du profil actif (`profiles/<serial>_<model>.json`). |
| `connected` | `bool` | `true` si la RC est connectée via ADB, `false` lors d'une déconnexion (axes remis à `0.0`, boutons à `false`). |
| `axes.<cmd>.raw` | `int` | Valeur entière brute signée issue de `getevent` (pleine résolution, ex. `-32768..32767`). |
| `axes.<cmd>.norm` | `float` | Valeur linéaire normalisée dans `[-1.0, 1.0]`, **sans zone morte ni courbe expo** (seule l'inversion éventuelle est appliquée). |
| `raw_axes` | `object` | Dernières valeurs brutes de tous les codes `ABS_*` reçus. |
| `buttons.<cmd>` | `bool` | État instantané (`true` = enfoncé, `false` = relâché) des commandes attribuées (issues de `DJI embedded joystick` ou `gpio-keys`). |
| `raw_events` | `array` | Événements `EV_KEY` ayant déclenché le paquet (source, type, code, valeur). |

## 4. Exemple de réception (Python)

```python
import json, socket

sock = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
sock.bind(("127.0.0.1", 5005))
while True:
    data, _ = sock.recvfrom(8192)
    pkt = json.loads(data.decode("utf-8"))
    print(pkt["seq"], pkt["axes"].get("yaw"), pkt["buttons"].get("rth"))
```
