"""Exercise the public DDC command boundary without sending any monitor commands.
The fixture uses ddcutil 3.0.2 brief output from a Legion Y34wz-30.
"""
import unittest
from pathlib import Path
from unittest.mock import patch
import picture as p

READ = """VCP 10 C 76 100
VCP 12 C 75 100
VCP 14 SNC x05
VCP 60 SNC x31
VCP 62 C 0 100
VCP E0 CNC x00 x06 x00 x05
VCP EA CNC x00 x01 x00 x00
VCP EF CNC x00 x09 x00 x01
VCP F9 CNC x00 x0a x00 x00"""
DETECT = """Display 1
   I2C bus:  /dev/i2c-4
   DRM_connector:           card1-DP-3
      Mfg id:               LEN - Lenovo Group Limited
      Model:                Y34wz-30
      Product code:         26544  (0x67b0)
"""


class Picture(unittest.TestCase):
    def setUp(self):
        self.enterContext(patch.object(p, "displays", return_value=[Path("card1-DP-3")]))
        self.run = self.enterContext(patch.object(p, "ddc"))
        self.run.side_effect = lambda *args: DETECT if "detect" in args else READ

    def test_read_only(self):
        values = p.control()["values"]
        self.assertEqual(values, {"brightness":76, "contrast":75, "temperature":5,
            "input":49, "volume":0, "overdrive":5, "dynamic":0, "hdr":1, "game":0})
        self.assertFalse(self.writes())

    def writes(self):
        return [c.args for c in self.run.call_args_list if "setvcp" in c.args]

    def test_binding(self):
        for bad in ("", DETECT + DETECT, DETECT.replace("DP-3","DP-1"),
                    DETECT.replace("67b0","0000"), DETECT.replace("Y34","Y35")):
            self.run.return_value = bad
            self.run.side_effect = None
            self.assertEqual(p.control("volume", 22)["status"], "unbound")
        self.assertFalse(self.writes())

    def test_invalid_display_cannot_supply_missing_identity(self):
        mixed = DETECT.replace("DP-3","DP-1").replace("67b0","0000") + (
            "Invalid display\n   DRM_connector: card1-DP-3\n   Product code: 26544 (0x67b0)\n")
        self.run.side_effect = lambda *args: mixed if "detect" in args else READ
        result = p.control("brightness", 44)
        self.assertFalse(self.writes())
        self.assertEqual(result["status"], "unbound")

    def test_bounds(self):
        for key, value in (("input", 17), ("overdrive", 2), ("hdr", 2), ("volume", 101),
                           ("brightness", -1), ("red", 50), ("unknown", 1)):
            self.assertEqual(p.control(key,value)["status"], "unavailable")
        self.assertFalse(self.writes())

    def test_readback(self):
        self.assertEqual(p.control("hdr", 0)["status"], "mismatch")
        self.assertEqual(self.writes()[0][-3:], ("setvcp", "EF", "0"))
        self.assertEqual(len(self.writes()), 1)
        self.run.side_effect = [DETECT, READ, "", READ.replace("x09 x00 x01","x09 x00 x00")]
        self.assertEqual(p.control("hdr", 0)["status"], "ok")
        self.assertEqual(len(self.writes()), 2)

    def test_live_write_is_bounded_and_does_not_rescan_settings(self):
        for name, value in (("brightness", 101), ("volume", -1), ("input", 15), ("hdr", 2)):
            self.assertEqual(p.control(name, value, live=True)["status"], "unavailable")
        self.assertFalse(self.writes())
        for key, code, value in (("brightness", "10", 89), ("hdr", "EF", 1)):
            self.assertEqual(p.control(key, value, live=True)["status"], "sent")
            self.assertEqual(self.writes()[-1][-4:], ("--noverify", "setvcp", code, str(value)))
        self.assertFalse(any("getvcp" in c.args for c in self.run.call_args_list))
        self.run.side_effect = lambda *args: DETECT + DETECT
        self.assertEqual(p.control("brightness", 45, live=True)["status"], "unbound")
        self.assertEqual(len(self.writes()), 2)

    def test_read_only_touched_sliders(self):
        result = p.control(check=["brightness", "volume"])
        self.assertEqual(result["values"], {"brightness":76, "volume":0})
        self.assertEqual(self.run.call_args.args[-4:], ("getvcp", "10", "62", "--brief"))
        self.assertFalse(self.writes())
