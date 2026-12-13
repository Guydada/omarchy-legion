"""Replay vendor fixtures without touching live controllers.
Use temporary sysfs, state and theme trees for all mutation tests.
"""
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch
import legion as l


class Protocol(unittest.TestCase):
    def test_solid(self):
        expected = Path(__file__).with_name("solid.hex").read_text().strip()
        self.assertEqual(l.frame(["#123456"], 42).hex(), expected)

    def test_zones(self):
        colors = "010203 112233 445566 778899 aabbcc ddee0f".split()
        self.assertEqual(l.frame(colors, 85)[95:140].hex(),
            "010203010203010203112233112233445566445566445566778899778899aabbccaabbccaabbccddee0fddee0f")

    def test_invalid(self):
        for colors, level in [([], 0), (["123456"] * 5, 1), (["fffffe"], 101),
                              (["123456"], -1), (["#fFf"], 50), (["<img/>"], 0)]:
            with self.assertRaises(ValueError):
                l.frame(colors, level)


class Controller(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.base = Path(temp.name)
        self.enterContext(patch.object(l, "STORE", self.base / "state.json"))
        self.enterContext(patch.object(l, "THEME", self.base / "colors.toml"))

    def display(self, name):
        path = self.base / "class/drm" / name
        path.mkdir(parents=True)
        (path / "status").write_text("connected")
        data = bytearray.fromhex("00ffffffffffff0030aeb067") + bytearray(116)
        data[-1] = -sum(data) % 256
        (path / "edid").write_bytes(data)

    def hid(self, name):
        path = self.base / "class/hidraw" / name / "device"
        path.mkdir(parents=True)
        (path / "uevent").write_text("HID_ID=0003:000017EF:000010AC")
        (path / "report_descriptor").write_bytes(bytes.fromhex(
            "05010900a1018501150026ff0019012908953f75088102150026ff0019012908"
            "91028502150026ff0019012908953f75088102150026ff0019012908"
            "91020600ff0901a10185720901150026ff00750895a7b102c0c0"))
        return path

    def test_selection(self):
        def status():
            return l.discover(self.base, self.base)[0]
        self.assertEqual(status(), "absent")
        self.display("DP-1")
        self.assertEqual(status(), "usb")
        hid = self.hid("hidraw1")
        self.assertEqual(status(), "permission")
        (self.base / "hidraw1").touch()
        self.assertEqual(status(), "ready")
        (hid / "report_descriptor").write_bytes(b"")
        self.assertEqual(status(), "unsupported")
        self.hid("hidraw2")
        self.assertEqual(status(), "ambiguous")
        self.display("DP-2")
        self.assertEqual(status(), "ambiguous")

    @patch.object(l, "send", return_value="sent")
    def test_opt_in(self, send):
        def theme(value):
            l.THEME.write_text("".join(f'color{i} = "{value}"\n' for i in range(1,7)))
        theme("#ff1122")
        l.execute("save", ["000000"], 80)
        l.execute("refresh", [], None)
        l.execute("dry-run", ["123456"], 42)
        send.assert_not_called()
        l.execute("theme", [], 41)
        l.execute("refresh", [], None)
        self.assertEqual(send.call_count, 1)
        theme("#aabbcc")
        l.execute("refresh", [], None)
        self.assertEqual(send.call_count, 2)
        send.assert_called_with(l.frame(["aabbcc"], 41))
        l.execute("apply", ["000000"], 0)
        theme("#ffffaa")
        l.execute("refresh", [], None)
        self.assertEqual(send.call_count, 3)
        self.assertEqual(l.read_state()["library"][0]["level"], 80)

    @patch.object(l, "send", return_value="usb")
    def test_no_false_success(self, send):
        self.assertEqual(l.execute("apply", ["#111111"], 50)["status"], "usb")
        self.assertFalse(l.STORE.exists())

    @patch.object(l, "discover", return_value=("ready", Path("/dev/null")))
    def test_descriptor_reaches_kernel(self, discover):
        import errno
        ioctl = l.fcntl.ioctl

        def stub(handle, cmd, buf):
            if cmd == 0x80084803:
                return l.struct.pack("=IHH", 3, 0x17ef, 0x10ac)
            if cmd == 0x80044801:
                return l.struct.pack("=I", 86)
            self.assertEqual(cmd, 0x90044802)
            return ioctl(handle, cmd, buf)

        with patch.object(l.fcntl, "ioctl", stub), self.assertRaises(OSError) as error:
            l.send(l.frame(["123456"], 42))
        self.assertEqual(error.exception.errno, errno.ENOTTY)

    @patch.object(l, "discover", return_value=("ready", Path("/dev/null")))
    def test_send_checks_handle(self, discover):
        fixture = (self.hid("hidraw1") / "report_descriptor").read_bytes()
        report = l.frame(["abcdef"], 32)
        sent = []

        def ioctl(handle, cmd, buf):
            if cmd == 0x80084803:
                return l.struct.pack("=IHH", 3, 0x17ef, 0x10ac)
            if cmd == 0x80044801:
                return l.struct.pack("=I", len(fixture))
            if cmd == 0x90044802:
                self.assertEqual(l.struct.unpack_from("=I", buf)[0], len(fixture))
                buf[4:4+len(fixture)] = fixture
                return 0
            sent.append((cmd, bytes(buf)))
            return len(buf)

        with patch.object(l.fcntl, "ioctl", ioctl):
            self.assertEqual(l.execute("status", [], None)["status"], "ready")
            self.assertEqual(sent, [])
            self.assertEqual(l.send(report), "sent")
            fixture = b"wrong controller"
            self.assertEqual(l.execute("status", [], None)["status"], "unsupported")
            self.assertEqual(l.send(report), "unsupported")
        self.assertEqual(sent, [(0xc0a84806, report)])

    @patch.object(l, "send", side_effect=AssertionError("unexpected USB write"))
    def test_library(self, send):
        l.STORE.write_text('{"saved":{"level":43,"colors":["#aabbcc"]}}')
        self.assertEqual(l.read_state()["library"][0]["name"], "Favorite")
        result = l.execute("save", ["#123456"], 22, " Moon ")
        self.assertEqual([x["name"] for x in result["library"]], ["Moon", "Favorite"])
        result = l.execute("save", ["#555555"], 11, "Moon")
        self.assertEqual(len(result["library"]), 2)
        self.assertEqual(result["library"][0]["level"], 11)
        result = l.execute("delete", [], None, "Moon")
        self.assertEqual(result["library"][0]["level"], 43)
        self.assertEqual(l.execute("delete", [], None, "Moon"), result)
        for bad in ["", "  ", "a" * 25, "<img>", "X\nY"]:
            with self.assertRaises(ValueError):
                l.execute("save", ["#ffffff"], 30, bad)
        self.assertEqual(l.read_state()["library"], result["library"])
